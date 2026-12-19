// Optional test tool, separate from zOrbit. Only record the explicitly named
// test foreground apps and the switcher. Never capture other windows or audio.
import AppKit
import AVFoundation
import ScreenCaptureKit

@available(macOS 15, *)
final class Recorder: NSObject, SCRecordingOutputDelegate {
    let target: URL
    init(target: URL) { self.target = target }

    func recordingOutputDidStartRecording(_ output: SCRecordingOutput) {
        FileManager.default.createFile(atPath: target.path + ".start", contents: nil)
    }

    func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) {
        FileManager.default.createFile(atPath: target.path + ".done", contents: nil)
    }

    func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: Error) {
        FileHandle.standardError.write(Data("Recording failed: \(error)\n".utf8))
        exit(1)
    }

    func record(pids: Set<pid_t>) async throws {
        guard CGPreflightScreenCaptureAccess() else { throw CocoaError(.fileReadNoPermission) }
        let share = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
        let allow: Set<String> = [
            "studio.z08.zorbit", "studio.z08.zorbit.integration",
            "studio.z08.zorbit.test.dune", "studio.z08.zorbit.test.tide",
        ]
        let apps = share.applications.filter {
            pids.contains($0.processID) && allow.contains($0.bundleIdentifier)
        }
        let lab = share.windows.first {
            $0.owningApplication?.bundleIdentifier == "studio.z08.zorbit.test.tide"
                && pids.contains($0.owningApplication?.processID ?? -1) && $0.frame.width > 1000
                && $0.frame.height > 680 && $0.windowLayer == 0
        }
        guard apps.count == 3, let lab,
            let screen = share.displays.first(where: { $0.frame.contains(lab.frame) })
        else {
            print("Cannot isolate test windows. \(apps.count) of 3 ready."); throw CocoaError(.fileNoSuchFile)
        }
        let filter = SCContentFilter(display: screen, including: apps, exceptingWindows: [])
        filter.includeMenuBar = false
        let config = SCStreamConfiguration()
        print("record display", screen.frame, "fixture", lab.frame, "content", filter.contentRect)
        config.sourceRect = CGRect(
            x: lab.frame.midX - screen.frame.minX - 512,
            y: lab.frame.midY - screen.frame.minY - 320,
            width: 1024, height: 640)
        config.width = 2048
        config.height = 1280
        config.capturesAudio = false
        config.captureMicrophone = false
        config.showsCursor = false
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.queueDepth = 5
        config.colorSpaceName = CGColorSpace.sRGB
        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        let output = SCRecordingOutputConfiguration()
        output.outputURL = target
        output.outputFileType = .mp4
        output.videoCodecType = .h264
        let recording = SCRecordingOutput(configuration: output, delegate: self)
        try stream.addRecordingOutput(recording)
        try await stream.startCapture()
        for _ in 0..<480 {
            try await Task.sleep(nanoseconds: 50_000_000)
            if FileManager.default.fileExists(atPath: target.path + ".stop") { break }
        }
        try await stream.stopCapture()
        for _ in 0..<120 {
            try await Task.sleep(nanoseconds: 50_000_000)
            if FileManager.default.fileExists(atPath: target.path + ".done") { return }
        }
        throw CocoaError(.fileWriteUnknown)
    }
}

@main
enum Record {
    static func main() async throws {
        guard #available(macOS 15, *), CommandLine.arguments.count == 5 else {
            throw CocoaError(.featureUnsupported)
        }
        let target = URL(fileURLWithPath: CommandLine.arguments[1])
        let pids = Set(CommandLine.arguments.dropFirst(2).compactMap { pid_t($0) })
        let recorder = Recorder(target: target)
        try await recorder.record(pids: pids)
    }
}
