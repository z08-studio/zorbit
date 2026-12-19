import AppKit
import ApplicationServices
import Carbon
import OrbitCore

private let orbitSignature: UInt32 = 0x7a4f7262

private func deliverShortcut(
    _ next: EventHandlerCallRef?, _ event: EventRef?,
    _ data: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let data else { return OSStatus(eventNotHandledErr) }
    var hotKey = EventHotKeyID(signature: 0, id: 0)
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID), nil,
        MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
    guard status == noErr, hotKey.signature == orbitSignature else { return OSStatus(eventNotHandledErr) }
    let driver = Unmanaged<ShortcutDriver>.fromOpaque(data).takeUnretainedValue()
    let key = hotKey.id
    let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
    MainActor.assumeIsolated { driver.registered(key, down: down) }
    return noErr
}

private func interceptCommand(
    _ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent,
    _ data: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let data else { return .passUnretained(event) }
    let driver = Unmanaged<ShortcutDriver>.fromOpaque(data).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated { driver.disabled() }
        return .passUnretained(event)
    }
    let flags = event.flags
    if type == .flagsChanged {
        if !flags.contains(.maskCommand) {
            MainActor.assumeIsolated { driver.commandLifted() }
        }
        return .passUnretained(event)
    }
    guard type == .keyDown || type == .keyUp else { return .passUnretained(event) }
    let key = Int(event.getIntegerValueField(.keyboardEventKeycode))
    guard key == kVK_Tab || key == kVK_Escape else { return .passUnretained(event) }
    let handled = MainActor.assumeIsolated {
        driver.command(key: key, down: type == .keyDown, flags: flags)
    }
    return handled ? nil : .passUnretained(event)
}

@MainActor
final class ShortcutDriver {
    enum Failure: Equatable {
        case accessibility, unavailable, conflict, interrupted
    }
    var pressed: ((Bool) -> Void)?
    var release: (() -> Void)?
    var cancel: (() -> Void)?
    var statusChanged: (() -> Void)?
    private(set) var active: Shortcut?
    private(set) var failure: Failure?
    private var handler: EventHandlerRef?
    private var primary = [EventHotKeyRef]()
    private var temporary = [EventHotKeyRef]()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var gesture = OverrideGesture()
    private var switching = false
    private var context: UnsafeMutableRawPointer { Unmanaged.passUnretained(self).toOpaque() }

    var isHeld: Bool {
        let flags = CGEventSource.flagsState(.combinedSessionState)
        switch active {
        case .optionTab, .optionSpace: return flags.contains(.maskAlternate)
        case .controlOptionTab: return flags.contains([.maskAlternate, .maskControl])
        case .commandTab: return flags.contains(.maskCommand)
        case nil: return false
        }
    }

    func start(_ shortcut: Shortcut) {
        stop()
        failure = nil
        for choice in shortcut.alternatives() {
            if choice == .commandTab {
                guard AXIsProcessTrusted() else { failure = .accessibility; continue }
                guard installTap() else { failure = .unavailable; continue }
            } else if !installHotKeys(choice) {
                if failure == nil { failure = .conflict }
                continue
            }
            active = choice
            break
        }
    }

    func stop() {
        stopSwitching()
        gesture = OverrideGesture()
        for key in primary { UnregisterEventHotKey(key) }
        primary = []
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        active = nil
    }

    func startSwitching() {
        guard !switching else { return }
        switching = true
        guard let active, active != .commandTab else { return }
        let mask = carbonMask(active)
        for extra in [UInt32(0), UInt32(shiftKey)] {
            if let ref = register(kVK_Escape, mask | extra, 10 + UInt32(temporary.count)) {
                temporary.append(ref)
            }
        }
    }

    func stopSwitching() {
        switching = false
        for key in temporary { UnregisterEventHotKey(key) }
        temporary = []
    }

    private func carbonMask(_ choice: Shortcut) -> UInt32 {
        UInt32(optionKey) | (choice == .controlOptionTab ? UInt32(controlKey) : 0)
    }

    private func register(_ code: Int, _ mask: UInt32, _ identifier: UInt32) -> EventHotKeyRef? {
        var key: EventHotKeyRef?
        let id = EventHotKeyID(signature: orbitSignature, id: identifier)
        let result = RegisterEventHotKey(
            UInt32(code), mask, id, GetApplicationEventTarget(),
            UInt32(kEventHotKeyExclusive), &key)
        return result == noErr ? key : nil
    }

    private func installHotKeys(_ choice: Shortcut) -> Bool {
        if handler == nil {
            let events = [
                EventTypeSpec(
                    eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                EventTypeSpec(
                    eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
            ]
            guard
                InstallEventHandler(
                    GetApplicationEventTarget(), deliverShortcut, events.count,
                    events, context, &handler) == noErr
            else { return false }
        }
        let key = choice == .optionSpace ? kVK_Space : kVK_Tab
        let mask = carbonMask(choice)
        guard let forward = register(key, mask, 1) else { return false }
        guard let reverse = register(key, mask | UInt32(shiftKey), 2) else {
            UnregisterEventHotKey(forward)
            return false
        }
        primary = [forward, reverse]
        return true
    }

    fileprivate func registered(_ id: UInt32, down: Bool) {
        if id >= 10 {
            if down && switching { cancel?() }
        } else if down {
            pressed?(id == 2)
        } else if switching && !isHeld {
            release?()
        }
    }

    private func installTap() -> Bool {
        let mask =
            (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.keyUp.rawValue)
            | (CGEventMask(1) << CGEventType.flagsChanged.rawValue)
        guard
            let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap,
                options: .defaultTap, eventsOfInterest: mask,
                callback: interceptCommand, userInfo: context)
        else { return false }
        guard let runSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            return false
        }
        tap = port
        source = runSource
        CFRunLoopAddSource(CFRunLoopGetMain(), runSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        if !CGEvent.tapIsEnabled(tap: port) { stop(); return false }
        return true
    }

    fileprivate func command(key: Int, down: Bool, flags: CGEventFlags) -> Bool {
        guard active == .commandTab else { return false }
        let result = gesture.route(
            key == kVK_Tab ? .tab : .escape, down: down,
            command: flags.contains(.maskCommand), shift: flags.contains(.maskShift),
            otherModifiers: !flags.intersection([.maskControl, .maskAlternate]).isEmpty, switching: switching)
        switch result {
        case .pass: return false
        case .consume: return true
        case .choose(let backwards): pressed?(backwards)
        case .cancel: cancel?()
        }
        return true
    }

    fileprivate func commandLifted() {
        if switching { release?() }
    }

    fileprivate func disabled() {
        // Leave system shortcuts intact. Restoring the override requires a visible retry.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.active == .commandTab else { return }
            self.cancel?()
            self.start(.optionTab)
            self.failure = .interrupted
            self.statusChanged?()
        }
    }
}
