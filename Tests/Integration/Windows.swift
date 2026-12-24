import AppKit
import ApplicationServices
import OrbitCore

/// Model the separate Accessibility attributes Chrome exposes across Spaces
/// without moving a real window or switching the test computer's desktop.
@MainActor
private final class WindowApplication: NSApplication {
    private(set) var listed: [NSWindow]?
    private(set) var primary: NSWindow?
    private var focused: NSWindow?
    weak var raised: NSWindow?

    func report(_ windows: [NSWindow]?, main: NSWindow? = nil, focus: NSWindow? = nil) {
        listed = windows
        primary = main
        focused = focus
    }

    override func accessibilityWindows() -> [Any]? { listed ?? super.accessibilityWindows() }
    override func accessibilityMainWindow() -> Any? {
        listed == nil ? super.accessibilityMainWindow() : primary
    }
    override func accessibilityFocusedWindow() -> Any? {
        listed == nil ? super.accessibilityFocusedWindow() : focused
    }
}

// Model the main and minimized states without changing Spaces or the Dock.
@MainActor
private final class DocumentWindow: NSWindow {
    var minimized = false
    override func isAccessibilityMain() -> Bool {
        if let app = NSApp as? WindowApplication, app.listed != nil { return app.primary === self }
        return super.isAccessibilityMain()
    }
    override func isAccessibilityMinimized() -> Bool { minimized }
    override func setAccessibilityMinimized(_ value: Bool) { minimized = value }

    // Transparent, inactive test windows can have ambiguous screen ordering.
    // Verify the actual recipient of each AXRaise, even for identical titles.
    override func accessibilityPerformRaise() -> Bool {
        guard isVisible, let app = NSApp as? WindowApplication else { return false }
        app.raised = self
        orderFront(nil)
        return true
    }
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
        // Wait for the fixture's event loop and AX server before measuring
        // the response time of a running app. Do not prefetch its windows.
        request()
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 3)
        var role: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXRoleAttribute as CFString, &role)
        precondition(
            status == .success && role as? String == kAXApplicationRole, "Fixture AX server not ready")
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
        alarm(30)
        let app = WindowApplication.shared as! WindowApplication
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
        let resume = DispatchSemaphore(value: 0)
        let respond: @MainActor @Sendable (String) -> Void = { command in
            switch command {
            case "frame":
                let frame = windows[1].frame
                let origin = CGPoint(x: frame.minX, y: NSScreen.screens[0].frame.maxY - frame.maxY)
                let bounds = NSStringFromRect(CGRect(origin: origin, size: frame.size))
                FileHandle.standardOutput.write(Data("\(bounds)\n".utf8))
                return
            case "move": windows[1].setFrameOrigin(NSPoint(x: 45, y: 25))
            case "rename": windows[1].title = "Changed"
            case "close": windows[2].close()
            case "minimize": windows[0].setAccessibilityMinimized(true)
            case "single": windows[1].close()
            case "split": app.report([windows[0]], main: windows[1], focus: windows[1])
            case "primary": app.report([windows[0]], main: windows[1], focus: windows[0])
            case "focus": app.report([windows[0]], main: windows[0], focus: windows[1])
            case "duplicate": app.report([windows[0]], main: windows[0], focus: windows[0])
            case "panel": app.report([windows[0]], main: windows[0], focus: windows[3])
            case "listOnly": app.report([windows[0], windows[1]])
            case "reset": app.report(nil)
            default: break
            }
            let number = app.raised.flatMap { windows.firstIndex(of: $0) } ?? -1
            app.raised = nil
            let state = windows[0].isAccessibilityMinimized() ? "minimized" : "normal"
            FileHandle.standardOutput.write(Data("\(number) \(state)\n".utf8))
            // Mimic a browser busy on its UI thread just as the dial appears.
            if command == "busy" { Thread.sleep(forTimeInterval: 0.145) }
            if command == "transition" { Thread.sleep(forTimeInterval: 0.29) }
            // Release at the retry decision, independent of how macOS schedules
            // the two processes. The timeout is only a deadlock watchdog.
            if command == "block" {
                precondition(resume.wait(timeout: .now() + 3) == .success, "Fixture was not resumed")
            }
        }
        DispatchQueue.global().async {
            while let command = readLine() {
                if command == "resume" { resume.signal() }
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
        await checkSlowRecovery(child)
        child.request("close")
        let stale = await source.raise(renamed.firstIndex(of: "Night")!)
        precondition(!stale, "A closed target must not activate the surviving document")
        await checkSpaces(child)
        await checkPreviousSpace(child)
        try await checkLifetime(child.pid)
        child.request("busy")
        let delayed = await ApplicationWindows(pids: [child.pid]).discover()
        guard delayed?.count == 2 else {
            print("Missing two-window prompt after a short UI stall")
            exit(1)
        }
        let stalled = await checkDialRetry(child)
        child.request("minimize")
        let subset = await stalled.discover()
        let stillTimedOut = await stalled.didTimeOut
        precondition(!stillTimedOut, "A timeout must not poison the next visit")
        let names = await stalled.titles()
        precondition(subset?.rows.map(\.isMinimized) == [false, true] && names == ["Changed", "Day"])
        let restored = await stalled.raise(1)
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
        print(
            "WindowCheck passed for Spaces, busy apps, duplicate titles, raising, closing, restoration, panels and instances."
        )
    }

    private static func checkDialRetry(_ child: Fixture) async -> ApplicationWindows {
        let sources = WindowSources()
        let chrome = sources.source(for: "com.google.Chrome", pids: [child.pid])!
        for browsing in [false, true] {
            child.request("block")
            var decisions = 0
            let picker = await chrome.discoverForDial {
                decisions += 1
                child.request("resume")
                return browsing
            }
            let timedOut = await chrome.didTimeOut
            precondition(decisions == 1, "Only one retry decision per highlight")
            if browsing {
                precondition(picker?.count == 2 && !timedOut, "A held dial recovers when Chrome responds")
            } else {
                precondition(picker == nil && timedOut, "A confirmed choice must not retry")
            }
        }
        return chrome
    }

    private static func checkSlowRecovery(_ child: Fixture) async {
        // A slow check for a missing third window must not hide two live ones.
        let source = ApplicationWindows(pids: [child.pid]) { _ in
            Thread.sleep(forTimeInterval: 0.38)
            return []
        }
        let initial = await source.discover()
        precondition(initial?.count == 3)
        child.request("listOnly")
        let current = await source.discover()
        guard current?.count == 2 else {
            print("A slow offscreen check discarded the two live windows")
            exit(1)
        }
        child.request("reset")
    }

    private static func checkSpaces(_ child: Fixture) async {
        child.request("split")
        let split = ApplicationWindows(pids: [child.pid])
        guard var picker = await split.discover(), picker.count == 2 else {
            print("Missing the main window when AXWindows only lists the other Space")
            exit(1)
        }
        let names = await split.titles()
        precondition(names == ["Changed", "Day"], "The main window must stay first")
        picker.step(1)
        precondition(picker.selectedTarget == .window(1))
        let other = await split.raise(1)
        precondition(other && child.request() == "0 normal")
        let raised = await split.raise(0)
        precondition(raised && child.request() == "1 normal", "Recheck the same sources on confirmation")

        child.request("primary")
        let primary = await ApplicationWindows(pids: [child.pid]).discover()
        precondition(primary?.count == 2, "A main window can differ from the focused window")

        child.request("focus")
        let focus = ApplicationWindows(pids: [child.pid])
        let options = await focus.discover()
        let focusedNames = await focus.titles()
        precondition(options?.count == 2 && focusedNames == ["Day", "Changed"])
        let focused = await focus.raise(1)
        precondition(focused && child.request() == "1 normal")
        child.request("duplicate")
        let vanished = await focus.raise(1)
        precondition(!vanished, "Do not activate a different window when a target disappears")
        for command in ["duplicate", "panel"] {
            child.request(command)
            let only = await ApplicationWindows(pids: [child.pid]).discover()
            precondition(only == nil, "Duplicate references and panels do not create windows")
        }
        child.request("listOnly")
        let listed = await ApplicationWindows(pids: [child.pid]).discover()
        precondition(listed?.count == 2, "The list alone is sufficient when optional attributes are missing")

        child.request("split")
        // A 290 ms fixture sleep can overrun the first lookup on a busy Mac.
        // Exercise the same held-dial path that a Chrome user actually takes.
        let sources = WindowSources()
        let slow = sources.source(for: "com.google.Chrome", pids: [child.pid])!
        child.request("transition")
        let recovered = await slow.discoverForDial { true }
        guard recovered?.count == 2 else {
            print("Missing the cross-Space prompt after a 290 ms stall")
            exit(1)
        }
        child.request("reset")
    }

    private static func checkPreviousSpace(_ child: Fixture) async {
        // The WindowServer metadata is simulated. Both window references and
        // the AX calls used to validate and raise them belong to the fixture.
        let pid = child.pid
        let frame = NSRectFromString(child.request("frame"))
        precondition(!frame.isEmpty)
        let source = ApplicationWindows(pids: [pid]) { owner in owner == pid ? [frame] : [] }
        child.request("split")
        let initial = await source.discover()
        precondition(initial?.count == 2)
        child.request("duplicate")
        let abandoned = Task { await source.discover() }
        abandoned.cancel()
        let cancelled = await abandoned.value
        precondition(cancelled == nil, "A cancelled highlight cannot publish a new selection")
        let hidden = await source.discover()
        let names = await source.titles()
        precondition(hidden?.count == 2 && names == ["Day", "Changed"], "Recover the prior Space")
        let switched = await source.raise(1)
        precondition(switched && child.request() == "1 normal")
        child.request("move")
        let stale = await source.raise(1)
        precondition(!stale, "Do not raise a remembered window with stale offscreen bounds")
        let one = await source.discover()
        precondition(one == nil, "Stale references must not create a prompt")
        child.request("reset")
        let restored = await source.discover()
        precondition(restored?.count == 2, "Live windows replace the previous snapshot")
    }

    private static func checkLifetime(_ pid: pid_t) async throws {
        let sources = WindowSources(lifetime: .milliseconds(40))
        func chrome() -> ApplicationWindows? { sources.source(for: "com.google.Chrome", pids: [pid]) }
        precondition(sources.source(for: "com.google.Chrome", pids: []) == nil)
        let first = chrome()!
        let replacement = sources.source(for: "com.google.Chrome", pids: [pid + 1])
        precondition(first !== replacement, "Changing Chrome processes drops their old handles")
        let current = chrome()!
        let other = sources.source(for: "com.example.editor", pids: [pid])
        precondition(other !== sources.source(for: "com.example.editor", pids: [pid]))
        sources.clear(pid: pid + 1)
        precondition(current === chrome(), "Switching away and back keeps the Chrome handles")
        sources.clear(pid: pid)
        let next = chrome()!
        precondition(current !== next, "A terminated process loses its handles")
        sources.clear()
        let last = chrome()!
        precondition(last !== next, "Disabling selection drops the handles")
        try await Task.sleep(for: .milliseconds(100))
        precondition(last !== chrome(), "Unused handles expire")
        sources.clear()
    }
}
