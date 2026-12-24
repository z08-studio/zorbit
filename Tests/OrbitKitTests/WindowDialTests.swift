import AppKit
import OrbitCore
import Testing
@testable import OrbitKit

@Test("Window controls fit entirely inside the landscape, including on paged dials")
func windowGeometry() throws {
    for edge: CGFloat in [240, 360, 560, 900] {
        for count in [1, 3, 6, 12, 18, 30, 120] {
            let layout = OrbitLayout(count: count, shortEdge: edge)
            var picker = try #require(WindowPicker(minimized: Array(repeating: false, count: 17)))
            picker.step(0)
            let dial = WindowDial(layout: layout, picker: picker)
            for rect in [dial.countButton] + dial.rows.map(dial.row) {
                for x in [rect.minX, rect.maxX] {
                    for y in [rect.minY, rect.maxY] {
                        #expect(dial.contains(CGPoint(x: x, y: y)))
                    }
                }
            }
            #expect(!dial.contains(layout.position(of: 0)))
        }
    }
}

@MainActor
private func makeDial(_ art: CenterArt = .standard) -> DialView {
    _ = NSApplication.shared
    let icon = NSImage(size: .init(width: 32, height: 32))
    let items = (0..<12).map { OrbitItem(id: "\($0)", name: "App \($0)", icon: icon) }
    let layout = OrbitLayout(count: items.count, shortEdge: 900)
    let dial = DialView(frame: CGRect(x: 0, y: 0, width: layout.diameter, height: layout.diameter))
    dial.show(
        items: items, layout: layout, selected: 2, edition: Edition(day: 20261218, minute: 1120),
        centerArt: art)
    return dial
}

@MainActor
private func key(_ code: UInt16, flags: NSEvent.ModifierFlags = [.option]) -> NSEvent {
    NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
        context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
}

@Test("Only a new app selection advances the paper while navigating windows")
@MainActor
func paperSelection() throws {
    let dial = makeDial(.paper)
    let first = try #require(dial.paperShape(at: .infinity))
    var index = 2
    dial.onStep = { [weak dial] delta in
        index += delta
        dial?.select(index)
    }
    dial.select(2, viaPointer: true)
    #expect(dial.paperShape(at: .infinity) == first)
    dial.keyDown(with: key(48))
    let second = try #require(dial.paperShape(at: .infinity))
    #expect(first != second)
    dial.offerWindows(WindowPicker(minimized: [false, false, true]))
    dial.keyDown(with: key(125))
    dial.setWindowTitles(["One", "Two", "Three"])
    dial.keyDown(with: key(125))
    #expect(dial.selectedWindow == 2)
    #expect(dial.paperShape(at: ProcessInfo.processInfo.systemUptime) == second)
    dial.keyDown(with: key(48, flags: [.option, .shift]))
    let third = try #require(dial.paperShape(at: .infinity))
    #expect(index == 2)
    #expect(dial.selectedWindow == nil)
    #expect(third != first && third != second)
    dial.clear()
    #expect(dial.paperShape(at: .infinity) == nil)
}

@Test("Window arrows, app navigation, cancellation and title lifetime are independent")
@MainActor
func windowKeys() throws {
    let dial = makeDial()
    var steps = [Int]()
    var opens = 0
    var cancelled = false
    dial.onStep = { steps.append($0) }
    dial.onWindowOpen = { opens += 1 }
    dial.onCancel = { cancelled = true }
    dial.keyDown(with: key(126))
    #expect(steps == [-1])
    dial.beginWindowSearch()
    #expect(!dial.deferWindowConfirmation())
    dial.keyDown(with: key(125))
    #expect(steps == [-1])
    dial.offerWindows(nil)
    #expect(!dial.isConfirmingWindow)
    #expect(steps == [-1, 1])
    let picker = try #require(WindowPicker(minimized: [false, false, true]))
    dial.beginWindowSearch()
    dial.keyDown(with: key(125))
    dial.offerWindows(picker)
    #expect(!dial.isConfirmingWindow)
    #expect(steps == [-1, 1])
    #expect(dial.selectedWindow == 1)
    #expect(opens == 1)
    dial.setWindowTitles(["One", "Two", "Three"])
    #expect(dial.accessibilityLabel()?.contains("Two") == true)
    dial.keyDown(with: key(126, flags: [.command]))
    dial.keyDown(with: key(126, flags: [.control, .option]))
    #expect(dial.selectedWindow == 2)
    #expect(opens == 1)
    dial.keyDown(with: key(48))
    dial.keyDown(with: key(123))
    #expect(steps == [-1, 1, 1, -1])
    dial.select(3)
    dial.setWindowTitles(["Stale", "Two", "Three"])
    #expect(dial.selectedWindow == nil)
    #expect(dial.accessibilityLabel() == "App 3")
    dial.offerWindows(picker)
    #expect(dial.selectedWindow == nil)
    dial.keyDown(with: key(125))
    dial.keyDown(with: key(53))
    #expect(cancelled)
    dial.clear()
    #expect(dial.selectedWindow == nil)
    #expect(!dial.isConfirmingWindow)
    #expect(dial.accessibilityLabel() == nil)
}

@Test("A fast release freezes the requested window without fetching titles or confirming twice")
@MainActor
func earlyWindowConfirmation() throws {
    let picker = try #require(WindowPicker(minimized: [false, false, true]))
    let dial = makeDial()
    var confirmations = [Int]()
    var steps = [Int]()
    dial.onWindowOpen = { Issue.record("No titles are needed after release") }
    dial.onStep = { steps.append($0) }
    dial.onConfirm = { [weak dial] in confirmations.append(dial?.selectedWindow ?? -1) }
    dial.beginWindowSearch()
    dial.keyDown(with: key(125))
    #expect(dial.deferWindowConfirmation())
    #expect(dial.isConfirmingWindow)
    dial.keyDown(with: key(125))
    dial.keyDown(with: key(48))
    dial.keyDown(with: key(36))
    #expect(confirmations.isEmpty)
    dial.offerWindows(picker)
    #expect(!dial.isConfirmingWindow)
    #expect(confirmations == [1])
    #expect(steps.isEmpty)
    dial.clear()
}

@Test("Esc cancels a queued release and missing windows fall back to app navigation")
@MainActor
func pendingWindowCancellation() {
    let dial = makeDial()
    var actions = [String]()
    dial.onStep = { actions.append("step \($0)") }
    dial.onConfirm = { actions.append("confirm") }
    dial.onCancel = { [weak dial] in
        actions.append("cancel")
        dial?.clear()
    }
    dial.beginWindowSearch()
    dial.keyDown(with: key(126))
    #expect(dial.deferWindowConfirmation())
    dial.offerWindows(nil)
    #expect(actions == ["step -1", "confirm"])
    dial.beginWindowSearch()
    dial.keyDown(with: key(125))
    dial.keyDown(with: key(126))
    #expect(!dial.deferWindowConfirmation())
    dial.keyDown(with: key(126))
    #expect(dial.deferWindowConfirmation())
    dial.keyDown(with: key(53))
    dial.offerWindows(WindowPicker(minimized: [false, true]))
    #expect(actions == ["step -1", "confirm", "cancel"])
    #expect(!dial.isConfirmingWindow)
    #expect(dial.selectedWindow == nil)
}

@Test("The count opens without confirming. Clicking a specific row works with hover disabled")
@MainActor
func windowClicks() throws {
    let dial = makeDial()
    let window = NSWindow(contentRect: dial.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = dial
    var picker = try #require(WindowPicker(minimized: [false, false, true]))
    let layout = OrbitLayout(count: 12, shortEdge: 900)
    dial.hoverEnabled = false
    dial.offerWindows(picker)
    var confirmations = 0
    var appSelections = 0
    dial.onConfirm = { confirmations += 1 }
    dial.onSelect = { _ in appSelections += 1 }
    func pointer(_ location: CGPoint, click: Bool) {
        let event = NSEvent.mouseEvent(
            with: click ? .leftMouseDown : .mouseMoved,
            location: dial.convert(location, to: nil), modifierFlags: [.option], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        if click { dial.mouseDown(with: event) } else { dial.mouseMoved(with: event) }
    }
    let badge = WindowDial(layout: layout, picker: picker).countButton
    pointer(CGPoint(x: badge.midX, y: badge.midY), click: true)
    #expect(dial.selectedWindow == 0)
    #expect(confirmations == 0)
    picker.step(0)
    let row = WindowDial(layout: layout, picker: picker).row(2)
    let atRow = CGPoint(x: row.midX, y: row.midY)
    pointer(atRow, click: false)
    #expect(dial.selectedWindow == 0)
    dial.hoverEnabled = true
    pointer(atRow, click: false)
    #expect(dial.selectedWindow == 2)
    dial.hoverEnabled = false
    dial.keyDown(with: key(125))
    pointer(atRow, click: true)
    #expect(dial.selectedWindow == 2)
    #expect(confirmations == 1)
    #expect(appSelections == 0)
    pointer(layout.position(of: 2), click: true)
    #expect(dial.selectedWindow == nil)
    #expect(confirmations == 2)
    #expect(appSelections == 1)
    dial.clear()
}

@Test("VoiceOver announces the session count separately from the window count")
func sessionAnnouncement() throws {
    let session = WindowPicker.Session(title: "Private title", isWorking: true)
    let single = try #require(WindowPicker(sessions: [session]))
    #expect(single.announcement.hasPrefix(localized("1 session.", "1 个会话，")))
    #expect(!single.announcement.contains(session.title))
    let mixed = try #require(
        WindowPicker(sessions: [session, session], windows: WindowPicker(minimized: [true, false])))
    #expect(mixed.announcement.hasPrefix(localized("2 sessions, 2 windows.", "2 个会话，2 个窗口，")))
}

@Test("Session navigation is explicit, stops ripples, and cannot carry a choice to another application")
@MainActor
func sessionNavigation() throws {
    let dial = makeDial()
    let picker = try #require(
        WindowPicker(
            sessions: [
                .init(title: "Review", isWorking: true), .init(title: "Tests", isWorking: false),
            ], windows: WindowPicker(minimized: [false, true])))
    dial.offerWindows(picker)
    #expect(dial.selectedTarget == nil)
    #expect(dial.accessibilityLabel()?.contains("Review") == false)
    #expect(!dial.deferWindowConfirmation())
    dial.keyDown(with: key(125))
    #expect(dial.selectedTarget == .session(0))
    #expect(dial.accessibilityLabel()?.contains("Review") == true)
    #expect(dial.ripples.layer?.sublayers?.allSatisfy { $0.animation(forKey: "ripple") == nil } == true)
    dial.setWindowTitles(["Window A", "Window B"])
    dial.keyDown(with: key(125))
    #expect(dial.selectedTarget == .session(1))
    dial.keyDown(with: key(125))
    #expect(dial.selectedTarget == .window(0))
    #expect(dial.accessibilityLabel()?.contains("Window A") == true)
    dial.select(4)
    #expect(dial.selectedTarget == nil)
    dial.clear()
    #expect(dial.accessibilityLabel() == nil)
}

@Test("A queued arrow resolves to the requested session, and cancelling discards late results")
@MainActor
func pendingSessionSelection() throws {
    let dial = makeDial()
    let picker = try #require(
        WindowPicker(sessions: [
            .init(title: "First", isWorking: true), .init(title: "Next", isWorking: false),
        ]))
    var choices = [WindowPicker.Target]()
    dial.onConfirm = { [weak dial] in
        if let target = dial?.selectedTarget { choices.append(target) }
    }
    dial.onCancel = { [weak dial] in dial?.clear() }
    dial.beginWindowSearch()
    dial.keyDown(with: key(125))
    dial.keyDown(with: key(125))
    #expect(dial.deferWindowConfirmation())
    dial.offerWindows(picker)
    #expect(choices == [.session(1)])
    dial.select(4)
    dial.beginWindowSearch()
    dial.keyDown(with: key(125))
    #expect(dial.deferWindowConfirmation())
    dial.keyDown(with: key(53))
    dial.offerWindows(picker)
    #expect(choices == [.session(1)])
    #expect(dial.selectedTarget == nil)
}

@Test("A two-window prompt returns after moving away and back, with one arrow choosing the other window")
@MainActor
func twoWindowPrompt() throws {
    let dial = makeDial(.ink)
    let pair = try #require(WindowPicker(minimized: [false, false]))
    let label = "App 2, \(pair.announcement)"
    for keyCode: UInt16 in [125, 126] {
        dial.select(2)
        dial.beginWindowSearch()
        dial.offerWindows(pair)
        #expect(dial.accessibilityLabel() == label)
        #expect(dial.selectedTarget == nil)
        dial.keyDown(with: key(keyCode))
        #expect(dial.selectedTarget == .window(1))
        dial.select(3)
        #expect(dial.accessibilityLabel() == "App 3")
        #expect(dial.selectedTarget == nil)
    }
    dial.clear()
}

@Test("A missing sidebar or timeout never sends a queued choice to a different app")
@MainActor
func unavailableChoices() {
    let dial = makeDial()
    var events = [String]()
    dial.onStep = { _ in events.append("step") }
    dial.onConfirm = { events.append("confirm") }
    dial.onCancel = { events.append("cancel") }
    dial.beginWindowSearch()
    dial.keyDown(with: key(125))
    #expect(dial.deferWindowConfirmation())
    dial.offerWindows(nil, unavailable: true)
    #expect(events == ["cancel"])
    #expect(dial.selectedTarget == nil)
    #expect(!dial.isConfirmingWindow)
    dial.clear()
}

@Test("The default dial keeps the print still and stops ripples when reading windows or dismissing")
@MainActor
func inkSelection() throws {
    #expect(CenterArt.standard == .ink)
    let dial = makeDial()
    let layers = try #require(dial.ripples.layer?.sublayers)
    let expected = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 2
    func running() -> Int { layers.filter { $0.animation(forKey: "ripple") != nil }.count }
    #expect(running() == expected)
    #expect(dial.paperShape(at: .infinity) == nil)
    dial.offerWindows(WindowPicker(minimized: [false, true]))
    #expect(running() == expected)
    dial.keyDown(with: key(125))
    #expect(running() == 0)
    #expect(dial.selectedWindow == 1)
    dial.select(2, viaPointer: true)
    #expect(running() == 0)
    dial.select(3)
    #expect(dial.accessibilityLabel() == "App 3")
    #expect(dial.selectedWindow == nil)
    #expect(running() == expected)
    dial.clear()
    #expect(running() == 0)
    for previous in [CenterArt.paper, .daylight] {
        let other = makeDial(previous)
        other.select(4)
        #expect(other.ripples.layer?.sublayers?.allSatisfy { $0.animationKeys()?.isEmpty != false } == true)
        other.clear()
    }
}
