import AppKit
import ApplicationServices
import OrbitKit
import OrbitCore

extension NSScreen {
    fileprivate var orbitNumber: NSNumber? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    }
}

/// NSWindow derives rectangular shadows from the backdrop surface on some
/// desktops. Draw the circular shadow explicitly, outside the masked material.
@MainActor
private final class DialBackdrop: NSView {
    var ink = false
    var padding: CGFloat { ink ? RippleView.padding : 24 }
    var cancelled: (() -> Void)?
    override var isOpaque: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        let rect = bounds.insetBy(dx: padding, dy: padding)
        g.saveGState()
        g.setShadow(
            offset: CGSize(width: 0, height: ink ? -2 : -5), blur: ink ? 8 : 16,
            color: NSColor.black.withAlphaComponent(ink ? 0.17 : 0.4).cgColor)
        g.setFillColor(NSColor.black.withAlphaComponent(0.94).cgColor)
        g.fillEllipse(in: rect.insetBy(dx: 0.6, dy: 0.6))
        g.restoreGState()
    }
    override func mouseDown(with event: NSEvent) { cancelled?() }
    override func rightMouseDown(with event: NSEvent) { cancelled?() }
}

@MainActor
private final class OrbitPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    let dial = DialView()
    private let glass = NSVisualEffectView()
    private let backdrop = DialBackdrop()

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 380),
            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        title = "zOrbit"
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [
            .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .transient, .ignoresCycle,
        ]
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.masksToBounds = true
        backdrop.wantsLayer = true
        backdrop.cancelled = { [weak self] in self?.dial.onCancel?() }
        contentView = backdrop
        backdrop.addSubview(dial.ripples)
        backdrop.addSubview(glass)
        glass.addSubview(dial)
        dial.autoresizingMask = [.width, .height]
        dial.wantsLayer = true
    }

    func display(_ snapshot: ApplicationList.Snapshot, in frame: CGRect, centerArt: CenterArt) {
        let layout = snapshot.session.layout
        let rect = layout.dialFrame(in: frame)
        backdrop.ink = centerArt == .ink
        let pad = backdrop.padding
        setFrame(rect.insetBy(dx: -pad, dy: -pad), display: false)
        backdrop.needsDisplay = true
        dial.ripples.frame = backdrop.bounds
        glass.frame = NSRect(origin: CGPoint(x: pad, y: pad), size: rect.size)
        glass.layer?.cornerRadius = layout.radius
        if glass.maskImage?.size != rect.size {
            glass.maskImage = NSImage(size: rect.size, flipped: false) { bounds in
                NSColor.white.setFill()
                NSBezierPath(ovalIn: bounds).fill()
                return true
            }
        }
        dial.frame = glass.bounds
        dial.show(
            items: snapshot.items, layout: layout, selected: snapshot.session.selected, edition: Edition(),
            centerArt: centerArt)
        makeKeyAndOrderFront(nil)
        makeFirstResponder(dial)
        dial.anchorPointer()
    }
}

@MainActor
final class SwitchController: NSObject {
    private let list = ApplicationList()
    private let panel = OrbitPanel()
    private let driver: ShortcutDriver
    private var active: ApplicationList.Snapshot?
    private var visibleFrame = CGRect.zero
    private var displayNumber: NSNumber?
    private var timer: Timer?
    private var outside: Any?
    private var liveMode = false
    private var lastClockCheck: TimeInterval = 0
    private var activationBefore: pid_t?
    private let windowSources = WindowSources()
    private final class Choices {
        let windows: ApplicationWindows?
        let sessions: (any SessionSource)?
        let owners: [ApplicationList.Entry]

        init(owners: [ApplicationList.Entry], windows: ApplicationWindows?, sessions: (any SessionSource)?) {
            self.owners = owners
            self.windows = windows
            self.sessions = sessions
        }
    }
    private var choices: Choices?
    private var lookup: Task<Void, Never>?
    private var activation: Task<Void, Never>?
    private var canInspect = false
    var pointerEnabled = true
    var centerArt: CenterArt = .standard {
        didSet { panel.dial.prepare(centerArt) }
    }
    var windowSelection = false {
        didSet {
            if oldValue && !windowSelection {
                windowSources.clear()
                cancel()
            }
        }
    }
    var chatGPTSessions = false {
        didSet {
            if oldValue && !chatGPTSessions { cancel() }
        }
    }
    var switchOrder: SwitchOrder {
        get { list.switchOrder }
        set { list.switchOrder = newValue }
    }
    var activationFailed: (() -> Void)?
    var windowFailed: (() -> Void)?
    var sessionFailed: (() -> Void)?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init(driver: ShortcutDriver) {
        self.driver = driver
        super.init()
        driver.pressed = { [weak self] reverse in self?.begin(reverse: reverse, preview: false) }
        driver.release = { [weak self] in self?.finish(confirm: true) }
        driver.cancel = { [weak self] in self?.finish(confirm: false) }
        let dial = panel.dial
        dial.onConfirm = { [weak self] in self?.finish(confirm: true) }
        dial.onCancel = { [weak self] in self?.finish(confirm: false) }
        dial.onModifiers = { [weak self] in self?.checkRelease() }
        dial.onStep = { [weak self] delta in self?.step(delta) }
        dial.onPage = { [weak self] delta in self?.step(delta, page: true) }
        dial.onWindowOpen = { [weak self] in self?.loadWindowTitles() }
        dial.onSelect = { [weak self] index in
            guard let self, let snapshot = active, snapshot.session.selected != index
            else { return }
            active?.session.select(index)
            panel.dial.select(index, viaPointer: true)
            findChoices()
        }
        list.terminated = { [weak self] pid in
            self?.windowSources.clear(pid: pid)
            if self?.active?.target.app.processIdentifier == pid { self?.finish(confirm: false) }
        }
        list.activated = { [weak self] pid in
            guard let self, active != nil, activationBefore != pid else { return }
            finish(confirm: false)
        }
        list.start()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.activeSpaceDidChangeNotification,
        ] {
            workspace.addObserver(self, selector: #selector(interrupted), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(interrupted),
            name: NSWindow.didResignKeyNotification, object: panel)
    }

    @objc private func screenChanged() {
        guard let active else { return }
        // Opening apps can resize the Dock by a point and trigger this notification.
        // Cancel only when the original display or the space for the dial is gone.
        guard let displayNumber,
            let screen = NSScreen.screens.first(where: { $0.orbitNumber == displayNumber }),
            active.session.layout.canStay(centeredIn: visibleFrame, on: screen.visibleFrame)
        else { finish(confirm: false); return }
    }

    @objc private func interrupted(_ notification: Notification) {
        if notification.name == NSWorkspace.sessionDidResignActiveNotification
            || notification.name == NSWorkspace.willSleepNotification
            || notification.name == NSWorkspace.screensDidSleepNotification
        {
            windowSources.clear()
            cancel()
            return
        }
        // Raising a window can itself change Spaces or move focus away from the panel.
        finish(confirm: false)
    }

    func cancel() {
        activation?.cancel()
        activation = nil
        finish(confirm: false)
    }
    func showPicker() { begin(reverse: false, preview: true) }

    private func begin(reverse: Bool, preview: Bool) {
        if active != nil && !preview && liveMode && !panel.dial.isConfirmingWindow {
            step(reverse ? -1 : 1)
            return
        }
        cancel()
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main
        else { return }
        let start = now
        activationBefore = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard
            let snapshot = list.snapshot(
                on: screen, at: start, reverse: reverse, preview: preview,
                allowSingleApp: windowSelection || chatGPTSessions)
        else {
            if preview { NSSound.beep() }
            return
        }
        if !preview && snapshot.entries.count == 1 && snapshot.target.app.isActive {
            guard
                windowSelection
                    || (chatGPTSessions
                        && ApplicationSessions.supports(snapshot.target.app.bundleIdentifier)),
                AXIsProcessTrusted()
            else { return }
        }
        visibleFrame = screen.visibleFrame
        displayNumber = screen.orbitNumber
        active = snapshot
        liveMode = !preview
        if preview {
            reveal(snapshot)
        } else {
            driver.startSwitching()
            if !driver.isHeld { finish(confirm: true); return }
        }
        guard active != nil else { return }
        // Only sample modifiers during the hold. No continuous event polling at rest.
        let timer = Timer(timeInterval: preview ? 1 : 0.008, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            MainActor.assumeIsolated { self.tick() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func checkRelease() {
        if liveMode && !driver.isHeld { finish(confirm: true) }
    }

    private func tick() {
        checkRelease()
        guard active != nil else { return }
        let now = self.now
        if active?.session.reveal(at: now) == true, let snapshot = active { reveal(snapshot) }
        if now - lastClockCheck >= 1 && panel.isVisible {
            panel.dial.refresh(edition: Edition())
            lastClockCheck = now
        }
    }

    private func reveal(_ snapshot: ApplicationList.Snapshot) {
        // A grant or revocation can happen while Settings is closed. Never
        // prompt here, and leave the quick switch path free of window discovery.
        canInspect = (windowSelection || chatGPTSessions) && AXIsProcessTrusted()
        if !canInspect { windowSources.clear() }
        panel.dial.hoverEnabled = pointerEnabled
        panel.display(snapshot, in: visibleFrame, centerArt: centerArt)
        findChoices()
        lastClockCheck = now
        outside = NSEvent.addGlobalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]) {
            [weak self] _ in self?.finish(confirm: false)
        }
    }

    private func step(_ delta: Int, page: Bool = false) {
        guard let oldIndex = active?.session.selected else { return }
        if page { active?.session.turnPage(delta) } else { active?.session.step(delta) }
        guard let snapshot = active else { return }
        if snapshot.target.app.isTerminated { finish(confirm: false); return }
        if snapshot.session.revealed {
            panel.dial.select(snapshot.session.selected)
            if oldIndex != snapshot.session.selected { findChoices() }
        }
    }

    private func clearChoices() {
        lookup?.cancel()
        lookup = nil
        choices = nil
    }

    private func findChoices() {
        clearChoices()
        guard canInspect, let target = active?.target, !target.app.isTerminated else { return }
        let sessions =
            chatGPTSessions
            ? ApplicationSessions.source(for: target.app.bundleIdentifier, pid: target.app.processIdentifier)
            : nil
        guard windowSelection || sessions != nil else { return }
        let owners = windowSelection ? list.instances(of: target) : []
        let windows = windowSources.source(
            for: target.app.bundleIdentifier, pids: owners.map(\.app.processIdentifier))
        let group = Choices(owners: owners, windows: windows, sessions: sessions)
        choices = group
        panel.dial.beginWindowSearch()
        let browsing: @MainActor @Sendable () -> Bool = { [weak self] in
            guard let self, choices === group, active?.target.app.isTerminated == false else { return false }
            return !panel.dial.isConfirmingWindow
        }
        lookup = Task { [weak self] in
            async let native = windows?.discoverForDial(retryWhile: browsing)
            async let chats = sessions?.discover()
            let picker = await WindowPicker(sessions: chats ?? [], windows: native)
            let timedOut = await windows?.didTimeOut == true
            guard let self, !Task.isCancelled, choices === group else { return }
            guard !target.app.isTerminated else { finish(confirm: false); return }
            lookup = nil
            if picker == nil { choices = nil }
            panel.dial.offerWindows(picker, unavailable: timedOut || sessions != nil)
        }
    }

    private func loadWindowTitles() {
        guard let group = choices, let source = group.windows else { return }
        lookup = Task { [weak self] in
            let titles = await source.titles()
            guard let self, !Task.isCancelled, choices === group else { return }
            lookup = nil
            panel.dial.setWindowTitles(titles)
        }
    }

    private func activate(_ choice: WindowPicker.Target, in group: Choices, app: ApplicationList.Entry) {
        activation = Task { [weak self] in
            defer {
                if !Task.isCancelled { self?.activation = nil }
            }
            let target: ApplicationList.Entry
            switch choice {
            case .session(let index):
                let opened = await group.sessions?.open(index)
                guard !Task.isCancelled else { return }
                guard opened == true else { self?.sessionFailed?(); return }
                target = app
            case .window(let index):
                let pid = await group.windows?.owner(at: index)
                guard !Task.isCancelled else { return }
                guard let owner = group.owners.first(where: { $0.app.processIdentifier == pid }),
                    !owner.app.isTerminated
                else { self?.windowFailed?(); return }
                let raised = await group.windows?.raise(index)
                guard !Task.isCancelled else { return }
                guard raised == true else { self?.windowFailed?(); return }
                target = owner
            }
            guard let self, !Task.isCancelled else { return }
            if !list.bringForward(target) { activationFailed?() }
        }
    }

    private func finish(confirm: Bool) {
        guard let old = active else { return }
        if confirm && panel.dial.deferWindowConfirmation() { return }
        let group = choices
        let choice = panel.dial.selectedTarget
        clearChoices()
        active = nil
        displayNumber = nil
        timer?.invalidate()
        timer = nil
        if let outside { NSEvent.removeMonitor(outside); self.outside = nil }
        if liveMode { driver.stopSwitching() }
        liveMode = false
        if old.session.revealed {
            panel.orderOut(nil)
            panel.dial.clear()
        }
        guard confirm, !old.target.app.isTerminated else { return }
        if let group, let choice {
            activate(choice, in: group, app: old.target)
        } else if !list.bringForward(old.target) {
            activationFailed?()
        }
    }
}
