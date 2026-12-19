import AppKit
import OrbitCore

/// This is the only surface invalidated between detents. The static plate, name
/// and app icons are drawn once for the selected app and stay in their own layer.
@MainActor
private final class FocusLight: NSView {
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
    private let painter = DialRenderer()
    private let light = FocusLight()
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
    private var layoutModel: OrbitLayout?
    private var items = [OrbitItem]()
    private var chosen = 0
    private var pointer = PointerIntent(at: .zero)
    private var scroll = WheelIntent()
    private var edition = Edition()
    private var tracking: NSTrackingArea?
    private var motion: (start: TimeInterval, angle: CGFloat, travel: CGFloat)?
    private var animation: Timer?
    private var voice: DispatchWorkItem?
    private let duration = 0.105
    private var workspace: NSWorkspace { .shared }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let next = NSTrackingArea(
            rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved],
            owner: self, userInfo: nil)
        addTrackingArea(next)
        tracking = next
    }

    public func show(items: [OrbitItem], layout: OrbitLayout, selected: Int, edition: Edition) {
        precondition(items.count == layout.count && items.indices.contains(selected))
        clear()
        if light.superview == nil {
            wantsLayer = true
            light.wantsLayer = true
            light.autoresizingMask = [.width, .height]
            light.setAccessibilityElement(false)
            light.paint = { [weak self] g in self?.drawLight(g) }
            addSubview(light)
        }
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
        needsDisplay = true
    }

    public func clear() {
        stopAnimating()
        voice?.cancel()
        voice = nil
        layoutModel = nil
        light.needsDisplay = true
        items.removeAll(keepingCapacity: true)
        setAccessibilityLabel(nil)
        needsDisplay = true
    }

    public func refresh(edition: Edition) {
        guard self.edition != edition else { return }
        self.edition = edition
        needsDisplay = true
    }

    private func updateName() {
        let name = items[chosen].name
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
            pointer = PointerIntent(at: convert(window.mouseLocationOutsideOfEventStream, from: nil))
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
        let canAnimate =
            !workspace.accessibilityDisplayShouldReduceMotion && samePage
            && abs(travel) < 2.3 && abs(travel) > 0.001
        stopAnimating()
        chosen = index
        light.needsDisplay = true
        updateName()
        if canAnimate {
            motion = (now, origin, travel)
            let timer = Timer(timeInterval: 1 / 90, repeats: true) { [weak self] timer in
                guard let self else { timer.invalidate(); return }
                MainActor.assumeIsolated {
                    let now = ProcessInfo.processInfo.systemUptime
                    if self.interpolated(now) == nil { self.stopAnimating() }
                    self.light.needsDisplay = true
                }
            }
            animation = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        needsDisplay = true
    }

    private func interpolated(_ now: TimeInterval) -> CGFloat? {
        guard let motion else { return nil }
        let t = max(0, (now - motion.start) / duration)
        if t >= 1 { return nil }
        return motion.angle + motion.travel * (1 - pow(1 - t, 3))
    }

    private func stopAnimating() {
        animation?.invalidate()
        animation = nil
        motion = nil
    }

    public override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext, let layout = layoutModel else { return }
        painter.draw(
            in: g, items: items, layout: layout, selected: chosen, edition: edition,
            scale: window?.backingScaleFactor ?? 2,
            highContrast: workspace.accessibilityDisplayShouldIncreaseContrast,
            solid: workspace.accessibilityDisplayShouldReduceTransparency,
            includeLight: false)
    }

    private func drawLight(_ g: CGContext) {
        guard let layout = layoutModel, items.indices.contains(chosen) else { return }
        let angle = interpolated(ProcessInfo.processInfo.systemUptime) ?? layout.angle(of: chosen)
        painter.paintLight(
            g, layout: layout, selected: chosen, angle: angle, color: items[chosen].color,
            highContrast: workspace.accessibilityDisplayShouldIncreaseContrast)
    }

    public override func mouseMoved(with event: NSEvent) {
        guard hoverEnabled, let layout = layoutModel else { return }
        let point = convert(event.locationInWindow, from: nil)
        if let hit = pointer.moved(point, in: layout, page: layout.page(of: chosen)), hit != chosen {
            onSelect?(hit)
        }
    }
    public override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }
    public override func mouseDown(with event: NSEvent) {
        guard let layout = layoutModel else { return }
        let point = convert(event.locationInWindow, from: nil)
        if let hit = layout.hit(point, page: layout.page(of: chosen)) {
            onSelect?(hit)
            onConfirm?()
        } else {
            onCancel?()
        }
    }
    public override func rightMouseDown(with event: NSEvent) { onCancel?() }
    public override func scrollWheel(with event: NSEvent) {
        guard let layout = layoutModel else { return }
        let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
        let delta = abs(dx) > abs(dy) ? dx : dy
        if let offset = scroll.push(
            delta: -delta, at: event.timestamp,
            precise: event.hasPreciseScrollingDeltas,
            began: event.phase.contains(.began), momentum: !event.momentumPhase.isEmpty)
        {
            if layout.pageCount > 1 { onPage?(offset) } else { onStep?(offset) }
        }
    }
    public override func flagsChanged(with event: NSEvent) { onModifiers?() }
    public override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: onCancel?()
        case 36, 76: onConfirm?()
        case 48: onStep?(event.modifierFlags.contains(.shift) ? -1 : 1)
        case 123, 126: onStep?(-1)
        case 124, 125: onStep?(1)
        case 116: onPage?(-1)
        case 121: onPage?(1)
        default: super.keyDown(with: event)
        }
    }
}
