import ApplicationServices
import Foundation
import OrbitCore

/// Exercise the production provider with an isolated Electron accessibility tree.
@main
struct SessionCheck {
    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ reason: String) { description = reason }
    }

    static func main() async {
        do {
            try await run()
            print("SessionCheck passed")
        } catch {
            print("SessionCheck failed: \(error)")
            exit(1)
        }
    }

    @MainActor
    private static func run() async throws {
        guard AXIsProcessTrusted() else { throw Failure("Use an Accessibility-authorized test host") }
        guard let executable = ProcessInfo.processInfo.environment["ELECTRON_PATH"] else {
            throw Failure("Set ELECTRON_PATH to a local Electron executable")
        }
        let files = FileManager.default
        let profile = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: profile, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: profile) }
        let child = Process()
        let input = Pipe()
        let output = Pipe()
        child.executableURL = URL(fileURLWithPath: executable)
        child.arguments = [URL(fileURLWithPath: "Tests/Integration/Sidebar.cjs").path, profile.path]
        child.standardInput = input
        child.standardOutput = output
        try child.run()
        defer {
            input.fileHandleForWriting.closeFile()
            child.waitUntilExit()
        }

        @discardableResult
        func request(_ command: String = "check") throws -> String {
            try input.fileHandleForWriting.write(contentsOf: Data((command + "\n").utf8))
            let response = output.fileHandleForReading.availableData
            guard !response.isEmpty else { throw Failure("Fixture stopped during \(command)") }
            return String(decoding: response, as: UTF8.self).trimmingCharacters(in: .newlines)
        }
        func check(_ result: Bool, _ reason: String) throws {
            if !result { throw Failure(reason) }
        }

        let pid = child.processIdentifier
        func source() throws -> any SessionSource {
            guard let provider = ApplicationSessions.source(for: "com.openai.codex", pid: pid)
            else { throw Failure("Missing provider") }
            return provider
        }

        // Chromium propagates changes asynchronously. Wait for the fixture's
        // new state on a separate provider before trying the original snapshot.
        func change(_ command: String, titles: [String], working: Int = 0) async throws {
            try request(command)
            let deadline = ContinuousClock.now + .seconds(2)
            repeat {
                try await Task.sleep(for: .milliseconds(50))
                let rows = try await source().discover()
                if rows.map(\.title) == titles && rows.filter(\.isWorking).count == working { return }
            } while ContinuousClock.now < deadline
            throw Failure("Wrong sidebar state after \(command)")
        }
        let initial = ["Build", "Pinned", "Twin", "Twin", "Working in Swift"]
        try await change("check", titles: initial, working: 2)
        try check(request() == "none", "Discovery activated a row")
        try check(ApplicationSessions.source(for: "com.google.Chrome", pid: pid) == nil, "Provider scope")
        let provider = try source()
        let rows = await provider.discover()
        try check(rows.map(\.title) == initial, "Working tasks, duplicate titles and sidebar boundaries")
        try check(rows.map(\.isWorking) == [true, true, false, false, false], "Task status labels")
        for (index, id) in ["job", "pinned", "one", "two", "idle"].enumerated() {
            try check(await provider.open(index), "Press \(id)")
            let deadline = ContinuousClock.now + .seconds(1)
            var actual = try request()
            while actual != id && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(25))
                actual = try request()
            }
            try check(actual == id, "Expected \(id), got \(actual)")
        }
        try await change(
            "rename", titles: ["Build", "Pinned", "Twin", "Changed", "Working in Swift"], working: 2)
        try check(await !provider.open(3), "Renamed button accepted")
        let remaining = ["Build", "Pinned", "Changed", "Working in Swift"]
        try await change("close", titles: remaining, working: 2)
        try check(await !provider.open(2), "Removed button accepted")
        try await change("chinese", titles: ["Build", "Pinned", "Changed", "旅行计划"], working: 2)
        let recent = ["Build", "Changed", "旅行计划"]
        try await change("done", titles: recent)
        try await change("more", titles: recent + (1...5).map { "Task \($0)" })
        try await change("hide", titles: [])
        try check(await !provider.open(0), "Hidden button accepted")
        try check(request() == "idle", "A stale choice changed the selection")
    }
}
