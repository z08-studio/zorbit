import AppKit
import OrbitCore
import Testing
@testable import OrbitKit

@Test("Session controls fit entirely inside the landscape, including on paged dials")
func sessionGeometry() throws {
    for edge: CGFloat in [240, 360, 560, 900] {
        for count in [1, 3, 6, 12, 18, 30, 120] {
            let layout = OrbitLayout(count: count, shortEdge: edge)
            var picker = try #require(
                SessionPicker(Array(repeating: .init(title: "Chat", isWorking: false), count: 8)))
            picker.step(0)
            let dial = SessionDial(layout: layout, picker: picker)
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

@Test("Only a new app selection advances the paper while navigating sessions")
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
    dial.offerSessions(samplePicker())
    dial.keyDown(with: key(125))
    dial.keyDown(with: key(125))
    #expect(dial.selectedSession == 1)
    #expect(dial.paperShape(at: ProcessInfo.processInfo.systemUptime) == second)
    dial.keyDown(with: key(48, flags: [.option, .shift]))
    let third = try #require(dial.paperShape(at: .infinity))
    #expect(index == 2)
    #expect(dial.selectedSession == nil)
    #expect(third != first && third != second)
    dial.clear()
    #expect(dial.paperShape(at: .infinity) == nil)
}

@Test("An ordinary app has no count and never defers arrows or release")
@MainActor
func appOnlyKeys() {
    let dial = makeDial()
    var steps = [Int]()
    dial.onStep = { steps.append($0) }
    for keyCode: UInt16 in [126, 125, 123, 124, 48] {
        dial.keyDown(with: key(keyCode))
        #expect(dial.selectedSession == nil)
        #expect(!dial.deferSessionConfirmation())
        #expect(dial.accessibilityLabel() == "App 2")
    }
    #expect(steps == [-1, 1, -1, 1, 1])
    dial.clear()
}

@Test("Scrolling an ordinary app advances the dial without requesting a list")
@MainActor
func appOnlyScroll() throws {
    let dial = makeDial()
    var steps = [Int]()
    dial.onStep = { steps.append($0) }
    for delta: Int32 in [-1, 1] {
        let scroll = try #require(
            CGEvent(
                scrollWheelEvent2Source: nil, units: .line, wheelCount: 1,
                wheel1: delta, wheel2: 0, wheel3: 0))
        let event = try #require(NSEvent(cgEvent: scroll))
        dial.scrollWheel(with: event)
        #expect(dial.selectedSession == nil)
        #expect(!dial.deferSessionConfirmation())
    }
    #expect(steps == [1, -1])
    dial.clear()
}

@Test("Changing apps clears a session choice and restores ordinary app navigation")
@MainActor
func sessionKeys() {
    let dial = makeDial()
    var steps = [Int]()
    var cancelled = false
    dial.onStep = { steps.append($0) }
    dial.onCancel = { cancelled = true }
    dial.beginSessionSearch()
    #expect(!dial.deferSessionConfirmation())
    dial.keyDown(with: key(125))
    dial.offerSessions(samplePicker())
    #expect(steps.isEmpty)
    #expect(dial.selectedSession == 0)
    #expect(dial.accessibilityLabel()?.contains("One") == true)
    dial.keyDown(with: key(126, flags: [.command]))
    #expect(dial.selectedSession == 2)
    dial.keyDown(with: key(48))
    dial.keyDown(with: key(123))
    #expect(steps == [1, -1])
    dial.select(3)
    #expect(dial.selectedSession == nil)
    #expect(dial.accessibilityLabel() == "App 3")
    dial.keyDown(with: key(125))
    #expect(steps == [1, -1, 1])
    dial.keyDown(with: key(53))
    #expect(cancelled)
    dial.clear()
    #expect(dial.accessibilityLabel() == nil)
}

@Test("A fast release freezes the requested session and confirms only once")
@MainActor
func earlySessionConfirmation() throws {
    let picker = try #require(samplePicker())
    let dial = makeDial()
    var confirmations = [Int]()
    var steps = [Int]()
    dial.onStep = { steps.append($0) }
    dial.onConfirm = { [weak dial] in confirmations.append(dial?.selectedSession ?? -1) }
    dial.beginSessionSearch()
    dial.keyDown(with: key(125))
    #expect(dial.deferSessionConfirmation())
    #expect(dial.isConfirmingSession)
    dial.keyDown(with: key(125))
    dial.keyDown(with: key(48))
    dial.keyDown(with: key(36))
    #expect(confirmations.isEmpty)
    dial.offerSessions(picker)
    #expect(!dial.isConfirmingSession)
    #expect(confirmations == [0])
    #expect(steps.isEmpty)
    dial.clear()
}

@Test("The count opens without confirming. Clicking a specific row works with hover disabled")
@MainActor
func sessionClicks() throws {
    let dial = makeDial()
    let window = NSWindow(contentRect: dial.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = dial
    var picker = try #require(samplePicker())
    let layout = OrbitLayout(count: 12, shortEdge: 900)
    dial.hoverEnabled = false
    dial.offerSessions(picker)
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
    let badge = SessionDial(layout: layout, picker: picker).countButton
    pointer(CGPoint(x: badge.midX, y: badge.midY), click: true)
    #expect(dial.selectedSession == 0)
    #expect(confirmations == 0)
    picker.step(0)
    let row = SessionDial(layout: layout, picker: picker).row(2)
    let atRow = CGPoint(x: row.midX, y: row.midY)
    pointer(atRow, click: false)
    #expect(dial.selectedSession == 0)
    dial.hoverEnabled = true
    pointer(atRow, click: false)
    #expect(dial.selectedSession == 2)
    dial.hoverEnabled = false
    dial.keyDown(with: key(125))
    pointer(atRow, click: true)
    #expect(dial.selectedSession == 2)
    #expect(confirmations == 1)
    #expect(appSelections == 0)
    pointer(layout.position(of: 2), click: true)
    #expect(dial.selectedSession == nil)
    #expect(confirmations == 2)
    #expect(appSelections == 1)
    dial.clear()
}

@Test("VoiceOver announces counts before selection and reads titles only for the selected row")
func sessionAnnouncement() throws {
    let session = SessionPicker.Session(title: "Private title", isWorking: true)
    let single = try #require(SessionPicker([session]))
    #expect(single.announcement.hasPrefix(localized("1 session.", "1 个会话，")))
    #expect(!single.announcement.contains(session.title))
    var picker = try #require(SessionPicker([session, .init(title: "  ", isWorking: false)]))
    #expect(picker.announcement.hasPrefix(localized("2 sessions.", "2 个会话，")))
    picker.step(1)
    #expect(picker.announcement.contains(session.title))
    #expect(picker.announcement.contains(localized("working", "运行中")))
    picker.step(1)
    #expect(picker.announcement.contains(localized("Session 2", "会话 2")))
    #expect(!picker.announcement.contains(session.title))
}

@Test("A queued arrow resolves to the requested session, and cancelling discards late results")
@MainActor
func pendingSessionSelection() throws {
    let dial = makeDial()
    let picker = try #require(
        SessionPicker([
            .init(title: "First", isWorking: true), .init(title: "Next", isWorking: false),
        ]))
    var choices = [Int]()
    dial.onConfirm = { [weak dial] in
        if let target = dial?.selectedSession { choices.append(target) }
    }
    dial.onCancel = { [weak dial] in dial?.clear() }
    dial.beginSessionSearch()
    dial.keyDown(with: key(125))
    dial.keyDown(with: key(125))
    #expect(dial.deferSessionConfirmation())
    dial.offerSessions(picker)
    #expect(choices == [1])
    dial.select(4)
    dial.beginSessionSearch()
    dial.keyDown(with: key(125))
    #expect(dial.deferSessionConfirmation())
    dial.keyDown(with: key(53))
    dial.offerSessions(picker)
    #expect(choices == [1])
    #expect(dial.selectedSession == nil)
}

@Test("A missing sidebar or timeout never sends a queued choice to a different app")
@MainActor
func unavailableChoices() {
    let dial = makeDial()
    var events = [String]()
    dial.onStep = { _ in events.append("step") }
    dial.onConfirm = { events.append("confirm") }
    dial.onCancel = { events.append("cancel") }
    dial.beginSessionSearch()
    dial.keyDown(with: key(125))
    #expect(dial.deferSessionConfirmation())
    dial.offerSessions(nil)
    #expect(events == ["cancel"])
    #expect(dial.selectedSession == nil)
    #expect(!dial.isConfirmingSession)
    dial.clear()
}

@Test("The default dial keeps the print still and stops ripples when reading sessions or dismissing")
@MainActor
func inkSelection() throws {
    #expect(CenterArt.standard == .ink)
    let dial = makeDial()
    let layers = try #require(dial.ripples.layer?.sublayers)
    let expected = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 2
    func running() -> Int { layers.filter { $0.animation(forKey: "ripple") != nil }.count }
    #expect(running() == expected)
    #expect(dial.paperShape(at: .infinity) == nil)
    dial.offerSessions(samplePicker())
    #expect(running() == expected)
    dial.keyDown(with: key(125))
    #expect(running() == 0)
    #expect(dial.selectedSession == 0)
    dial.select(2, viaPointer: true)
    #expect(running() == 0)
    dial.select(3)
    #expect(dial.accessibilityLabel() == "App 3")
    #expect(dial.selectedSession == nil)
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
