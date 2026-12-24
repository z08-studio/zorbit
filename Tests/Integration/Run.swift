import AppKit
import Carbon

struct TestFailure: Error, CustomStringConvertible {
    var description: String
    init(_ issue: String) { description = issue }
}

@main
@MainActor
enum Smoke {
    static let ws = NSWorkspace.shared
    static var switchPID: pid_t = 0
    static let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    static var initial: NSRunningApplication?
    static var fixtures = [NSRunningApplication]()
    static var owned = [Process]()
    static var held = false, shifted = false
    static var command: Bool { CommandLine.arguments.contains("--command") }
    static var modifier: Int { command ? kVK_Command : kVK_Option }
    static var mask: CGEventFlags { command ? .maskCommand : .maskAlternate }
    static var front: pid_t { ws.frontmostApplication?.processIdentifier ?? -1 }
    static var locked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return (session?["CGSSessionScreenIsLocked"] as? Bool == true)
            || ws.frontmostApplication?.bundleIdentifier == "com.apple.loginwindow"
    }
    static var uptime: Double { ProcessInfo.processInfo.systemUptime }
    static var entry: String { CommandLine.arguments.dropFirst().first ?? "" }

    static func main() {
        do {
            guard let pid = pid_t(entry),
                until(6, { NSRunningApplication(processIdentifier: pid)?.isFinishedLaunching == true }),
                let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
                ["studio.z08.zorbit.integration", "studio.z08.zorbit"].contains(bundle)
            else { throw TestFailure("Pass the PID of a running zOrbit instance.") }
            switchPID = pid
            guard !locked else { throw TestFailure("The session is locked. No test windows opened.") }
            guard CGPreflightPostEventAccess() else { throw TestFailure("No event posting access.") }
            let events: [CGEventType] = [.keyDown, .leftMouseDown, .mouseMoved, .scrollWheel]
            let idle =
                events.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min()
                ?? 0
            guard idle >= 12 else {
                throw TestFailure("User input is active. Try when the test Mac is idle.")
            }
            initial = ws.frontmostApplication
            if CommandLine.arguments.contains("--order") {
                try prepare(["Dune", "Tide", "Pine", "Ember"])
                try checkOrder()
            } else {
                try prepare(["Dune", "Tide"])
                if CommandLine.arguments.contains("--roster") {
                    guard bundle == "studio.z08.zorbit.integration" else {
                        throw TestFailure("Use the isolated roster build for this test.")
                    }
                    try roster()
                } else if CommandLine.arguments.contains("--record") {
                    try movie()
                } else {
                    try run()
                    if CommandLine.arguments.contains("--extra") { try extra() }
                }
            }
            cleanup()
            print("PASS")
        } catch {
            cleanup()
            FileHandle.standardError.write(Data("FAIL \(error)\n".utf8))
            exit(1)
        }
    }

    static func wait(_ time: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(time)) }

    @discardableResult
    static func until(_ limit: Double, _ condition: () -> Bool) -> Bool {
        let end = uptime + limit
        while uptime < end {
            if condition() { return true }
            wait(0.006)
        }
        return condition()
    }

    static func cleanup() {
        if shifted { shift(false) }
        if held { hold(false) }
        let restore = fixtures.contains(where: { $0.processIdentifier == front }) || front == switchPID
        if restore { _ = initial?.activate(options: []) }
        for p in owned where p.isRunning { p.terminate() }
    }

    static func prepare(_ names: [String]) throws {
        for name in names {
            if !fixtures.isEmpty { try ensureTarget() }
            let path = root.appendingPathComponent(".build/Fixtures/\(name).app/Contents/MacOS/\(name)")
            let p = Process()
            p.executableURL = path
            try p.run()
            owned.append(p)
            let pid = p.processIdentifier
            guard
                until(
                    8,
                    {
                        NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular
                            || !p.isRunning
                    }),
                p.isRunning,
                let app = NSRunningApplication(processIdentifier: pid)
            else { throw TestFailure("Could not launch \(name), running = \(p.isRunning).") }
            if !until(0.3, { front == pid }) { _ = app.activate(options: []) }
            guard until(4, { front == pid }) else {
                throw TestFailure("Could not activate \(name), requested \(pid), actual \(front)")
            }
            fixtures.append(app)
            wait(0.24)
        }
        wait(0.55)
        guard front == fixtures.last?.processIdentifier else { throw TestFailure("Lost initial focus.") }
        print("Live macOS test apps: \(names.joined(separator: ", ")).")
    }

    static func ensureTarget() throws {
        guard !locked, fixtures.contains(where: { $0.processIdentifier == front }) || front == switchPID
        else { throw TestFailure("Focus left the test windows. Stopped sending events.") }
    }

    static func event(_ code: Int, _ down: Bool, flags: CGEventFlags, modifier: Bool = false) {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)!
        if modifier { event.type = .flagsChanged }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }
    static func hold(_ on: Bool) {
        held = on
        event(modifier, on, flags: on ? mask : [], modifier: true)
    }
    static func shift(_ on: Bool) {
        shifted = on
        event(kVK_Shift, on, flags: on ? [mask, .maskShift] : mask, modifier: true)
    }
    static func key(_ code: Int = kVK_Tab, for time: TimeInterval = 0.019) throws {
        try ensureTarget()
        let code = code == kVK_Tab && CommandLine.arguments.contains("--space") ? kVK_Space : code
        let flags: CGEventFlags = shifted ? [mask, .maskShift] : mask
        event(code, true, flags: flags)
        wait(time)
        event(code, false, flags: flags)
    }
    static func windows() -> [[String: Any]] {
        let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return (list as? [[String: Any]] ?? []).filter {
            guard ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == switchPID,
                let b = $0[kCGWindowBounds as String] as? [String: Double],
                let w = b["Width"], let h = b["Height"]
            else { return false }
            return w > 120 && abs(w - h) < 3
        }
    }

    static func capture(_ file: String) throws {
        guard CGPreflightScreenCaptureAccess(),
            let win = windows().first, let id = win[kCGWindowNumber as String] as? NSNumber
        else { return }
        let output = root.appendingPathComponent("Local/\(file).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l", id.stringValue, output.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw TestFailure("Capture failed for \(file).") }
    }

    static func run() throws {
        let a = fixtures[0].processIdentifier, b = fixtures[1].processIdentifier
        var times = [Int]()
        var flashes = 0
        for i in 0..<10 {
            let target = i.isMultiple(of: 2) ? a : b
            try ensureTarget()
            hold(true)
            wait(0.018)
            try key()
            if !windows().isEmpty { flashes += 1 }
            let release = uptime
            hold(false)
            guard
                until(
                    1.3,
                    {
                        if !windows().isEmpty { flashes += 1 }
                        return front == target
                    })
            else { throw TestFailure("Quick switch \(i + 1) failed, target \(target), actual \(front).") }
            times.append(Int((uptime - release) * 1000))
            wait(0.115)
            if !windows().isEmpty { flashes += 1 }
        }
        print(
            "Ten verified foreground changes. Release-to-observed foreground ms \(times), overlay samples \(flashes)."
        )
        guard flashes == 0 else { throw TestFailure("Quick activation flashed") }
        hold(true)
        wait(0.02)
        try key()
        guard until(0.6, { !windows().isEmpty }) else { throw TestFailure("No dial when held.") }
        wait(0.16)
        try capture("hold")
        try key()
        wait(0.19)
        try capture("step")
        shift(true)
        try key()
        shift(false)
        wait(0.18)
        try capture("reverse")
        hold(false)
        guard until(0.85, { front == a && windows().isEmpty }) else {
            throw TestFailure("Reverse did not return to Dune")
        }
        print("Hold, advance, reverse and release chose Dune.")
        wait(0.20)
        hold(true)
        wait(0.02)
        try key()
        guard until(0.7, { !windows().isEmpty }) else { throw TestFailure("Second hold failed") }
        try key(kVK_Escape)
        guard until(0.6, { windows().isEmpty }) else { throw TestFailure("Escape left the dial open") }
        hold(false)
        wait(0.3)
        guard front == a else { throw TestFailure("Escape changed focus") }
        print("Escape preserved Dune.")
    }

    static func extra() throws {
        let a = fixtures[0].processIdentifier, b = fixtures[1].processIdentifier
        guard front == a else { throw TestFailure("Unknown initial target") }
        hold(true)
        wait(0.012)
        try key(for: 0.008)
        try key(for: 0.008)
        shift(true)
        try key(for: 0.008)
        shift(false)
        hold(false)
        guard until(0.65, { front == b }), windows().isEmpty else {
            throw TestFailure("Input lost before reveal")
        }
        wait(0.15)
        print("Burst input before the first frame selected Tide.")

        hold(true)
        wait(0.015)
        try key(for: 0.009)
        try key(kVK_Escape, for: 0.01)
        hold(false)
        wait(0.18)
        guard front == b && windows().isEmpty else { throw TestFailure("Early cancellation") }
        print("Early Escape preserved Tide.")

        if CGPreflightScreenCaptureAccess(), let origin = CGEvent(source: nil)?.location {
            hold(true)
            wait(0.015)
            try key()
            guard until(0.5, { !windows().isEmpty }), let win = windows().first,
                let rect = win[kCGWindowBounds as String] as? [String: Double],
                let x = rect["X"], let y = rect["Y"], let w = rect["Width"]
            else { throw TestFailure("No panel for pointer input") }
            wait(0.2)
            let middle = CGPoint(x: x + w / 2, y: y + w / 2)
            func move(_ point: CGPoint) {
                let e = CGEvent(
                    mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point,
                    mouseButton: .left)
                e?.flags = held ? mask : []
                e?.post(tap: .cghidEventTap)
                wait(0.2)
            }
            let first = CGPoint(x: x + w * 0.90, y: middle.y)
            let second = CGPoint(x: middle.x, y: y + w * 0.88)
            move(middle)
            move(first)
            try capture("point-east")
            move(second)
            try capture("point-south")
            let wheel = CGEvent(
                scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: -1,
                wheel2: 0, wheel3: 0)
            wheel?.location = second
            wheel?.flags = mask
            wheel?.post(tap: .cghidEventTap)
            wait(0.22)
            try capture("scrolled")
            try key(kVK_Escape)
            hold(false)
            wait(0.06)
            move(origin)
            guard front == b else { throw TestFailure("Pointer cancellation") }
            print("Captured east/south pointer and wheel checks. Escape preserved Tide.")
        }

        _ = fixtures[0].hide()
        wait(0.25)
        hold(true); wait(0.02); try key(); hold(false)
        guard until(1, { front == a && !fixtures[0].isHidden }) else {
            throw TestFailure("Hidden target restoration")
        }
        print("A hidden target returned to the foreground.")

        wait(0.2)
        hold(true)
        wait(0.02)
        try key()
        guard until(0.6, { !windows().isEmpty }) else { throw TestFailure("No dial for exit scenario") }
        owned[1].terminate()
        guard until(1.5, { windows().isEmpty }) else {
            throw TestFailure("No cancellation when target exited")
        }
        hold(false)
        wait(0.25)
        guard front == a else { throw TestFailure("Terminated target redirected focus") }
        print("Termination of the selected app cancelled the session.")
    }

    static func checkOrder() throws {
        // Dune -> Tide twice. End on Dune having just visited Pine, then Ember.
        // Ember must still come first. Second place distinguishes Smart from MRU.
        for index in [0, 1, 2, 3, 0] {
            try ensureTarget()
            let target = fixtures[index]
            _ = target.activate(options: [])
            guard until(1.1, { front == target.processIdentifier }) else {
                throw TestFailure("Could not focus test app \(index).")
            }
            wait(0.16)
        }
        let recent = CommandLine.arguments.contains("--recent")
        let tag = recent ? "recent" : "smart"
        let expected = recent ? fixtures[2] : fixtures[1]
        try ensureTarget()
        hold(true)
        wait(0.02)
        try key()
        guard until(0.8, { !windows().isEmpty }) else { throw TestFailure("Missing dial.") }
        wait(0.18)
        try capture("order-\(tag)-one")
        try key()
        wait(0.18)
        try capture("order-\(tag)-two")
        shift(true)
        try key()
        shift(false)
        wait(0.16)
        try key(kVK_Escape)
        hold(false)
        wait(0.12)
        guard front == fixtures[0].processIdentifier, windows().isEmpty else {
            throw TestFailure("Cancel changed the selected application.")
        }
        // Confirm the second choice before the visual reveal threshold.
        hold(true)
        wait(0.01)
        try key(for: 0.015)
        try key(for: 0.015)
        hold(false)
        guard until(1, { front == expected.processIdentifier && windows().isEmpty }) else {
            throw TestFailure("Second selection did not activate \(expected.localizedName ?? tag).")
        }
        print("Two presses in \(tag) order activated \(expected.localizedName ?? tag).")
        wait(0.18)
        hold(true)
        wait(0.012)
        try key()
        hold(false)
        guard until(1, { front == fixtures[0].processIdentifier }) else {
            throw TestFailure("The first press did not return to Dune.")
        }
        print("One press returned to Dune.")
    }

    static func roster() throws {
        let a = fixtures[0].processIdentifier, b = fixtures[1].processIdentifier
        let prefix = "studio.z08.zorbit.test."
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }),
            min(screen.visibleFrame.width, screen.visibleFrame.height) >= 800
        else { throw TestFailure("This set of diameter assertions needs an 800 pt visible short edge.") }
        func visibleDiameter() -> Double {
            guard let rect = windows().first?[kCGWindowBounds as String] as? [String: Double],
                let width = rect["Width"]
            else { return -1 }
            return width - 2 * 56  // The harness explicitly selects Ink Mountains with 56 pt ripple margins.
        }
        func open(_ diameter: Double) throws {
            try ensureTarget()
            hold(true)
            wait(0.02)
            try key()
            guard until(1, { visibleDiameter() == diameter }) else {
                throw TestFailure("Expected \(diameter) pt, got \(visibleDiameter()).")
            }
            wait(0.18)
        }
        func checkFocus(_ target: pid_t) throws {
            hold(false)
            guard until(1.2, { front == target && windows().isEmpty }) else {
                throw TestFailure("Expected foreground \(target), got \(front).")
            }
            wait(0.16)
        }
        for (count, diameter) in [(3, 282.0), (12, 380.0), (30, 520.0)] {
            for n in (owned.count + 1)...count {
                let name = String(format: "Orbit%02d", n)
                let p = Process()
                p.executableURL = root.appendingPathComponent(
                    ".build/Fixtures/\(name).app/Contents/MacOS/\(name)")
                try p.run()
                owned.append(p)
            }
            let expected = Set(owned.map(\.processIdentifier))
            guard
                until(
                    8,
                    {
                        let live = ws.runningApplications.filter {
                            $0.bundleIdentifier?.hasPrefix(prefix) == true && $0.activationPolicy == .regular
                                && $0.isFinishedLaunching && !$0.isTerminated
                        }
                        return Set(live.map(\.processIdentifier)) == expected
                    }), front == b
            else { throw TestFailure("Unexpected live process set for \(count) apps.") }
            try open(diameter)
            try capture("roster-\(count)")
            if count == 12 {
                for sample in 1...20 {
                    wait(0.5)
                    try ensureTarget()
                    guard visibleDiameter() == diameter else {
                        let flags = CGEventSource.flagsState(.combinedSessionState)
                        throw TestFailure(
                            "Hold sample \(sample). Panel \(visibleDiameter()), target \(front == b), option \(flags.contains(mask))."
                        )
                    }
                }
                try capture("roster-12-held")
                print("The dial stayed visible at the same size throughout a ten-second hold.")
            }
            for index in 1...count {
                try key(for: 0.018)
                wait(0.019)
                if count == 30 && index == 15 {
                    wait(0.18)
                    try capture("roster-30-opposite")
                }
            }
            try checkFocus(a)
            try open(diameter)
            shift(true)
            for _ in 0..<count {
                try key(for: 0.018)
                wait(0.019)
            }
            shift(false)
            try checkFocus(b)
            try open(diameter)
            try key()
            try key(kVK_Escape)
            guard until(0.65, { windows().isEmpty }) else {
                throw TestFailure("Escape left a visible panel.")
            }
            try checkFocus(b)
            if count == 30 {
                try open(diameter)
                try key(kVK_PageDown)
                wait(0.23)
                try capture("roster-30-page")
                try key(kVK_PageUp)
                wait(0.2)
                try checkFocus(a)
            }
            print(
                "\(count) regular processes, \(Int(diameter)) pt, full forward and reverse cycles, cancellation OK."
            )
        }
    }

    static func movie() throws {
        let recorder = Process()
        let name =
            "Local/switching-\(UInt64(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(6)).mp4"
        let target = root.appendingPathComponent(name).path
        recorder.executableURL = root.appendingPathComponent("Local/Record")
        recorder.arguments = [target, String(switchPID)] + fixtures.map { String($0.processIdentifier) }
        try recorder.run()
        defer {
            if recorder.isRunning {
                FileManager.default.createFile(atPath: target + ".stop", contents: nil)
                if !until(8, { !recorder.isRunning }) { recorder.terminate() }
            }
        }
        guard until(6, { FileManager.default.fileExists(atPath: target + ".start") || !recorder.isRunning }),
            recorder.isRunning
        else { throw TestFailure("Recording could not start.") }
        let a = fixtures[0].processIdentifier, b = fixtures[1].processIdentifier
        func begin(long: Bool) throws {
            try ensureTarget()
            hold(true)
            wait(0.032)
            try key()
            if long && !until(0.5, { !windows().isEmpty }) { throw TestFailure("Dial did not appear.") }
        }
        func finish(to pid: pid_t) throws {
            print("Releasing over \(front) with \(windows().count) panels. Target \(pid).")
            hold(false)
            guard until(1, { front == pid && windows().isEmpty }) else {
                throw TestFailure(
                    "Selection mismatch. Expected \(pid), actual \(front), panels \(windows().count)")
            }
        }
        wait(0.9)
        try begin(long: false)
        try finish(to: a)
        wait(0.87)
        try begin(long: false)
        try finish(to: b)
        wait(0.96)
        try begin(long: true)
        wait(1.25)
        try key()
        wait(0.71)
        try key()
        wait(0.65)
        shift(true)
        try key()
        wait(0.65)
        try key()
        shift(false)
        wait(0.89)
        try finish(to: a)
        wait(0.82)
        try begin(long: true)
        wait(1.05)
        try key(kVK_Escape)
        guard until(0.45, { windows().isEmpty }) else { throw TestFailure("Escape did not hide the panel.") }
        try finish(to: a)
        wait(0.84)
        try begin(long: true)
        wait(1.02)
        try finish(to: b)
        wait(0.95)
        FileManager.default.createFile(atPath: target + ".stop", contents: nil)
        guard until(8, { !recorder.isRunning }), recorder.terminationStatus == 0,
            FileManager.default.fileExists(atPath: target + ".done"),
            let size = try FileManager.default.attributesOfItem(atPath: target)[.size] as? NSNumber,
            size.intValue > 0
        else { throw TestFailure("Recording was not finalized.") }
        print("Recorded verified foreground changes in \(name)")
    }
}
