import AppKit
import OrbitCore

/// These layers never intercept a gesture or become accessibility targets.
@MainActor
private final class DialSurface: NSView {
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    var paint: ((CGContext) -> Void)?
    override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        g.clear(dirtyRect)
        paint?(g)
    }
}

@MainActor
public final class DialView: NSView {
    package let ripples = RippleView(frame: .zero)
    private let daylightPainter = DialRenderer(centerArt: .daylight)
    private let inkPainter = DialRenderer(centerArt: .ink)
    private let plate = DialSurface()
    private let light = DialSurface()
    private let paperLayer = DialSurface()
    private let framePainter = DialRenderer { g, rect, _ in
        g.clear(rect)
        CutPaper.surface(g, in: rect)
    }
    private var paper = PaperMotion()
    private var centerArt: CenterArt = .standard
    private var renderer: DialRenderer {
        switch centerArt {
        case .ink: inkPainter
        case .paper: framePainter
        case .daylight: daylightPainter
        }
    }
    public override var isFlipped: Bool { true }
    public override var acceptsFirstResponder: Bool { true }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    public var hoverEnabled = true
    public var onSelect: ((Int) -> Void)?
    public var onConfirm: (() -> Void)?
    public var onCancel: (() -> Void)?
    public var onStep: ((Int) -> Void)?
    public var onPage: ((Int) -> Void)?
    public var onModifiers: (() -> Void)?
    public var onWindowOpen: (() -> Void)?
    public var selectedWindow: Int? { windows?.selected }
    public var selectedTarget: WindowPicker.Target? { windows?.selectedTarget }
    private struct WindowSearch {
        var steps = 0
        var confirming = false
    }
    public var isConfirmingWindow: Bool { search?.confirming == true }
    private var windows: WindowPicker?
    private var search: WindowSearch?
    private var windowAnchor: CGPoint?
    private var layoutModel: OrbitLayout?
    private var items = [OrbitItem]()
    private var chosen = 0
    private var pointer = PointerIntent(at: .zero)
    private var scroll = WheelIntent()
    private var edition = Edition()
    private var tracking: NSTrackingArea?
    private var motion: (start: TimeInterval, angle: CGFloat, travel: CGFloat)?
    private var animation: CADisplayLink?
    private var voice: DispatchWorkItem?
    private let duration = 0.105
    private var workspace: NSWorkspace { .shared }

    package func prepare(_ art: CenterArt) {
        guard art == .ink else { return }
        InkMountains.prepare()
        if !workspace.accessibilityDisplayShouldReduceMotion { ripples.prepare() }
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let next = NSTrackingArea(
            rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved],
            owner: self, userInfo: nil)
        addTrackingArea(next)
        tracking = next
    }

    public func show(
        items: [OrbitItem], layout: OrbitLayout, selected: Int, edition: Edition,
        centerArt: CenterArt = .standard
    ) {
        precondition(items.count == layout.count && items.indices.contains(selected))
        clear()
        if plate.superview == nil {
            wantsLayer = true
            for surface in [paperLayer, plate, light] {
                surface.wantsLayer = true
                surface.setAccessibilityElement(false)
                addSubview(surface)
            }
            paperLayer.paint = { [weak self] g in self?.drawPaper(g) }
            plate.paint = { [weak self] g in self?.drawPlate(g) }
            light.paint = { [weak self] g in self?.drawLight(g) }
        }
        self.centerArt = centerArt
        paperLayer.isHidden = centerArt != .paper
        if centerArt == .paper {
            paper.advance(at: ProcessInfo.processInfo.systemUptime, animated: false)
            paperLayer.frame = CGRect(center: layout.center, radius: layout.core)
            paperLayer.layer?.cornerRadius = layout.core
            paperLayer.layer?.masksToBounds = true
            paperLayer.needsDisplay = true
        }
        plate.frame = bounds
        light.frame = bounds
        light.needsDisplay = true
        self.items = items
        layoutModel = layout
        self.edition = edition
        chosen = selected
        scroll = WheelIntent()
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        updateName()
        anchorPointer()
        plate.needsDisplay = true
        if centerArt == .ink {
            ripples.play(
                radius: layout.radius, reduceMotion: workspace.accessibilityDisplayShouldReduceMotion)
        }
    }

    public func clear() {
        stopAllMotion()
        paperLayer.isHidden = true
        voice?.cancel()
        voice = nil
        layoutModel = nil
        resetWindows()
        light.needsDisplay = true
        items.removeAll(keepingCapacity: true)
        setAccessibilityLabel(nil)
        plate.needsDisplay = true
    }

    public func refresh(edition: Edition) {
        guard centerArt != .ink, self.edition != edition else { return }
        self.edition = edition
        plate.needsDisplay = true
    }

    private func updateName() {
        let name = items[chosen].name + (windows.map { ", \($0.announcement)" } ?? "")
        setAccessibilityLabel(name)
        voice?.cancel()
        guard workspace.isVoiceOverEnabled else { return }
        let announcement = DispatchWorkItem { [weak self] in
            guard let self, self.window?.isVisible == true else { return }
            NSAccessibility.post(
                element: self, notification: .announcementRequested,
                userInfo: [
                    .announcement: name, .priority: NSAccessibilityPriorityLevel.high.rawValue,
                ])
        }
        voice = announcement
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09, execute: announcement)
    }

    public func anchorPointer() {
        if let window {
            let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
            pointer = PointerIntent(at: point)
            windowAnchor = point
        }
    }

    private func resetWindows() {
        windows = nil
        search = nil
        windowAnchor = nil
    }

    public func beginWindowSearch() {
        search = WindowSearch()
    }

    /// A plain release never waits on another process. If an arrow already
    /// requested a window, freeze that choice until discovery finishes or Esc.
    public func deferWindowConfirmation() -> Bool {
        guard let steps = search?.steps, steps != 0 else { return false }
        search?.confirming = true
        return true
    }

    public func offerWindows(_ picker: WindowPicker?, unavailable: Bool = false) {
        guard layoutModel != nil else { return }
        let pending = search
        search = nil
        windows = picker
        if let pending, pending.steps != 0 {
            // A missing sidebar or an unresponsive application is different
            // from a confirmed single window. Never redirect a queued choice.
            if unavailable && picker == nil {
                if pending.confirming { onCancel?() }
                return
            }
            if pending.confirming {
                // No title request or redraw is needed after the user let go.
                if picker == nil { onStep?(pending.steps) } else { windows?.step(pending.steps) }
                onConfirm?()
            } else {
                verticalStep(pending.steps)
            }
        } else if picker != nil {
            updateName()
            plate.needsDisplay = true
        }
    }

    public func setWindowTitles(_ titles: [String]) {
        guard selectedWindow != nil else { return }
        windows?.setTitles(titles)
        updateName()
        plate.needsDisplay = true
    }

    private func verticalStep(_ delta: Int) {
        if search != nil {
            search?.steps += delta
            return
        }
        guard windows != nil else { onStep?(delta); return }
        let opening = selectedWindow == nil
        windows?.step(delta)
        anchorPointer()
        updateName()
        plate.needsDisplay = true
        if opening {
            // Keep text stationary over a settled background while reading titles.
            stopAllMotion()
            paperLayer.needsDisplay = true
            light.needsDisplay = true
            onWindowOpen?()
        }
    }

    public func select(_ index: Int, viaPointer: Bool = false) {
        guard let layout = layoutModel, items.indices.contains(index) else { return }
        if !viaPointer { anchorPointer() }
        guard index != chosen else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let origin = interpolated(now) ?? layout.angle(of: chosen)
        let travel = (layout.angle(of: index) - origin).remainder(dividingBy: .pi * 2)
        let samePage = layout.page(of: chosen) == layout.page(of: index)
        let animate = !workspace.accessibilityDisplayShouldReduceMotion
        let moveLight = animate && samePage && abs(travel) < 2.3 && abs(travel) > 0.001
        motion = moveLight ? (now, origin, travel) : nil
        chosen = index
        resetWindows()
        if centerArt == .ink { ripples.play(radius: layout.radius, reduceMotion: !animate) }
        if centerArt == .paper {
            paper.advance(at: now, animated: animate)
            paperLayer.needsDisplay = true
        }
        updateName()
        plate.needsDisplay = true
        light.needsDisplay = true
        if motion != nil || paper.isMoving(at: now) {
            if animation == nil, window != nil {
                let link = displayLink(target: self, selector: #selector(animateFrame(_:)))
                link.preferredFrameRateRange = .init(minimum: 30, maximum: 60, preferred: 60)
                link.add(to: .main, forMode: .common)
                animation = link
            }
        } else {
            stopDisplayLink()
        }
    }

    @objc private func animateFrame(_ link: CADisplayLink) {
        guard link === animation else { return }
        if workspace.accessibilityDisplayShouldReduceMotion {
            stopAllMotion()
            paperLayer.needsDisplay = true
            light.needsDisplay = true
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        if motion != nil {
            if interpolated(now) == nil { motion = nil }
            light.needsDisplay = true
        }
        if centerArt == .paper { paperLayer.needsDisplay = true }
        if motion == nil && !paper.isMoving(at: now) { stopDisplayLink() }
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopAllMotion()
        }
    }

    private func interpolated(_ now: TimeInterval) -> CGFloat? {
        guard let motion else { return nil }
        let t = max(0, (now - motion.start) / duration)
        if t >= 1 { return nil }
        return motion.angle + motion.travel * (1 - pow(1 - t, 3))
    }

    private func stopAllMotion() {
        stopDisplayLink()
        ripples.stop()
    }

    // The focus light settles well before the independent ripples disappear.
    private func stopDisplayLink() {
        animation?.invalidate()
        animation = nil
        motion = nil
        paper.settle()
    }

    func paperShape(at now: TimeInterval) -> PaperShape? {
        guard layoutModel != nil, centerArt == .paper else { return nil }
        return paper.shape(at: now)
    }

    private func drawPaper(_ g: CGContext) {
        let now = ProcessInfo.processInfo.systemUptime
        guard let layout = layoutModel, let shape = paperShape(at: now) else { return }
        let angle = interpolated(now) ?? layout.angle(of: chosen)
        CutPaper.layers(g, in: paperLayer.bounds, shape: shape, angle: angle)
    }

    private func drawPlate(_ g: CGContext) {
        guard let layout = layoutModel else { return }
        renderer.draw(
            in: g, items: items, layout: layout, selected: chosen, edition: edition,
            scale: window?.backingScaleFactor ?? 2,
            highContrast: workspace.accessibilityDisplayShouldIncreaseContrast,
            solid: workspace.accessibilityDisplayShouldReduceTransparency,
            includeLight: false, windows: windows)
    }

    private func drawLight(_ g: CGContext) {
        guard let layout = layoutModel, items.indices.contains(chosen) else { return }
        let angle = interpolated(ProcessInfo.processInfo.systemUptime) ?? layout.angle(of: chosen)
        renderer.paintLight(
            g, layout: layout, selected: chosen, angle: angle, color: items[chosen].color,
            highContrast: workspace.accessibilityDisplayShouldIncreaseContrast)
    }

    public override func mouseMoved(with event: NSEvent) {
        guard hoverEnabled, !isConfirmingWindow, let layout = layoutModel else { return }
        let point = convert(event.locationInWindow, from: nil)
        if let windows {
            let dial = WindowDial(layout: layout, picker: windows)
            if dial.contains(point) {
                if let anchor = windowAnchor, hypot(point.x - anchor.x, point.y - anchor.y) < 4 { return }
                windowAnchor = nil
                if let index = dial.row(at: point), index != selectedWindow {
                    self.windows?.select(index)
                    updateName()
                    plate.needsDisplay = true
                }
                return
            }
        }
        if let hit = pointer.moved(point, in: layout, page: layout.page(of: chosen)), hit != chosen {
            onSelect?(hit)
        }
    }
    public override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }
    public override func mouseDown(with event: NSEvent) {
        guard !isConfirmingWindow, let layout = layoutModel else { return }
        let point = convert(event.locationInWindow, from: nil)
        if let windows {
            let dial = WindowDial(layout: layout, picker: windows)
            if dial.contains(point) {
                if selectedWindow == nil && dial.countButton.insetBy(dx: -5, dy: -5).contains(point) {
                    verticalStep(0)
                } else if let index = dial.row(at: point) {
                    self.windows?.select(index)
                    onConfirm?()
                } else {
                    onCancel?()
                }
                return
            }
        }
        if let hit = layout.hit(point, page: layout.page(of: chosen)) {
            resetWindows()
            onSelect?(hit)
            onConfirm?()
        } else {
            onCancel?()
        }
    }
    public override func rightMouseDown(with event: NSEvent) { onCancel?() }
    public override func scrollWheel(with event: NSEvent) {
        guard !isConfirmingWindow, let layout = layoutModel else { return }
        let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
        let delta = abs(dx) > abs(dy) ? dx : dy
        if let offset = scroll.push(
            delta: -delta, at: event.timestamp,
            precise: event.hasPreciseScrollingDeltas,
            began: event.phase.contains(.began), momentum: !event.momentumPhase.isEmpty)
        {
            if let windows,
                WindowDial(layout: layout, picker: windows)
                    .contains(convert(event.locationInWindow, from: nil))
            {
                verticalStep(offset)
            } else if layout.pageCount > 1 {
                onPage?(offset)
            } else {
                onStep?(offset)
            }
        }
    }
    public override func flagsChanged(with event: NSEvent) { onModifiers?() }
    public override func keyDown(with event: NSEvent) {
        guard !isConfirmingWindow || event.keyCode == 53 else { return }
        switch event.keyCode {
        case 53: onCancel?()
        case 36, 76: onConfirm?()
        case 48: onStep?(event.modifierFlags.contains(.shift) ? -1 : 1)
        case 123: onStep?(-1)
        case 124: onStep?(1)
        case 126: verticalStep(-1)
        case 125: verticalStep(1)
        case 116: onPage?(-1)
        case 121: onPage?(1)
        default: super.keyDown(with: event)
        }
    }
}
