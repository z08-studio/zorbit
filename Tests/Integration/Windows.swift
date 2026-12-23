import AppKit
import ApplicationServices
import OrbitCore

// A prohibited app has no Dock icon. Supply just the minimized attribute so
// restoration can be verified without sending any windows to the user's Dock.
@MainActor
private final class DocumentWindow: NSWindow {
    var minimized = false
    override func isAccessibilityMinimized() -> Bool { minimized }
    override func setAccessibilityMinimized(_ value: Bool) { minimized = value }
}

private struct Fixture {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    var pid: pid_t { process.processIdentifier }

    init() throws {
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = ["--fixture"]
        process.standardInput = input
        process.standardOutput = output
        try process.run()
    }

    @discardableResult
    func request(_ command: String = "check") -> String {
        input.fileHandleForWriting.write(Data("\(command)\n".utf8))
        let data = output.fileHandleForReading.availableData
        precondition(!data.isEmpty, "Window fixture terminated")
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
    }

    func stop() {
        input.fileHandleForWriting.closeFile()
        process.waitUntilExit()
    }
}

@main @MainActor
struct WindowCheck {
    private static func fixture() {
        alarm(15)
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let rect = NSRect(x: 0, y: 0, width: 210, height: 120)
        let windows: [NSWindow] = (0..<4).map { i in
            let window: NSWindow
            if i == 3 {
                let panel = NSPanel(
                    contentRect: rect, styleMask: [.titled, .utilityWindow], backing: .buffered, defer: false)
                panel.isFloatingPanel = true
                window = panel
            } else {
                window = DocumentWindow(
                    contentRect: rect, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                    backing: .buffered, defer: false)
            }
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.isReleasedWhenClosed = false
            window.title = ["Day", "Night", "Night", "Tools"][i]
            window.orderBack(nil)
            return window
        }
        let respond: @MainActor @Sendable (String) -> Void = { command in
            switch command {
            case "rename": windows[1].title = "Changed"
            case "close": windows[2].close()
            case "minimize": windows[0].setAccessibilityMinimized(true)
            case "single": windows[1].close()
            default: break
            }
            let front = app.orderedWindows.first { $0 is DocumentWindow && $0.isVisible }
            let number = front.flatMap { windows.firstIndex(of: $0) } ?? -1
            let state = windows[0].isAccessibilityMinimized() ? "minimized" : "normal"
            FileHandle.standardOutput.write(Data("\(number) \(state)\n".utf8))
        }
        DispatchQueue.global().async {
            while let command = readLine() {
                DispatchQueue.main.async { respond(command) }
            }
            exit(0)
        }
        app.run()
    }

    static func main() async throws {
        if CommandLine.arguments.contains("--fixture") { fixture(); return }
        guard AXIsProcessTrusted() else {
            print("WindowCheck requires an Accessibility-enabled test host. No permission was requested.")
            exit(77)
        }
        let child = try Fixture()
        defer { child.stop() }
        child.request()
        let source = ApplicationWindows(pids: [child.pid])
        let picker = await source.discover()
        precondition(picker?.count == 3 && picker?.rows.allSatisfy { $0.title.isEmpty } == true)
        let initial = await source.titles()
        precondition(initial.sorted() == ["Day", "Night", "Night"])
        child.request("rename")
        let renamed = await source.titles()
        for (name, index) in [("Changed", 1), ("Night", 2)] {
            let slot = renamed.firstIndex(of: name)!
            precondition(initial[slot] == "Night")
            let raised = await source.raise(slot)
            precondition(raised && child.request() == "\(index) normal")
        }
        child.request("close")
        let stale = await source.raise(renamed.firstIndex(of: "Night")!)
        precondition(!stale, "A closed target must not activate the surviving document")
        child.request("minimize")
        let next = ApplicationWindows(pids: [child.pid])
        let subset = await next.discover()
        let names = await next.titles()
        precondition(subset?.rows.map(\.isMinimized) == [false, true] && names == ["Changed", "Day"])
        let restored = await next.raise(1)
        precondition(restored && child.request() == "0 normal")
        child.request("single")
        let single = await ApplicationWindows(pids: [child.pid]).discover()
        precondition(single == nil)
        // Two instances with just one ordinary window each still form a menu.
        let other = try Fixture()
        defer { other.stop() }
        other.request("close")
        other.request("single")
        let both = ApplicationWindows(pids: [other.pid, child.pid])
        let pair = await both.discover()
        let first = await both.owner(at: 0), second = await both.owner(at: 1)
        precondition(
            pair?.count == 2 && first == other.pid && second == child.pid)
        print("WindowCheck passed for duplicate titles, raising, closing, restoration, panels and instances.")
    }
}
