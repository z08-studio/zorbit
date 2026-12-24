import AppKit
import OrbitCore
import OrbitKit

/// Interactive, local design study. No global shortcut and no application activation.
@MainActor
final class Preview {
    private let dial = DialView()
    private let hint = NSTextField(labelWithString: "")
    private let window: NSWindow
    private let source: [OrbitItem]
    private let sampleWindows = Studio.demoWindows()
    private let sampleIndex = 2
    private var session: SwitchSession!
    private var index = 1
    private var time = 1120
    private var day = 20261218
    private var centerArt: CenterArt = .standard
    private var keys: Any?
    private var showWindows = false
    private let sizes = [3, 12, 30]

    init(_ source: [OrbitItem], showWindows: Bool = false) {
        self.source = source
        self.showWindows = showWindows
        NSApp.setActivationPolicy(.regular)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 680),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = NSColor(srgbRed: 0.18, green: 0.26, blue: 0.29, alpha: 1)
        window.contentView?.addSubview(dial.ripples)
        window.contentView?.addSubview(dial)
        dial.prepare(centerArt)
        hint.frame = NSRect(x: 20, y: 12, width: 720, height: 22)
        hint.alignment = .center
        hint.textColor = .white
        hint.font = .systemFont(ofSize: 13, weight: .medium)
        window.contentView?.addSubview(hint)
        dial.onSelect = { [weak self] i in
            self?.session.select(i); self?.select(viaPointer: true)
        }
        dial.onStep = { [weak self] step in
            guard let self else { return }
            session.step(step)
            select()
        }
        dial.onPage = { [weak self] delta in
            guard let self else { return }
            session.turnPage(delta)
            select()
        }
        dial.onCancel = { NSApp.terminate(nil) }
        dial.onConfirm = { [weak self] in
            guard let self, self.showWindows else { return }
            var target = self.source[session.selected].name
            if let index = dial.selectedWindow { target += "  ·  " + sampleWindows.rows[index].title }
            hint.stringValue = localized("Selected \(target) in the preview", "预览选中「\(target)」")
            if session.selected == sampleIndex { dial.offerWindows(sampleWindows) }
        }
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            switch e.charactersIgnoringModifiers {
            case "s": index = (index + 1) % sizes.count; update()
            case "p":
                switch centerArt {
                case .ink: centerArt = .paper
                case .paper: centerArt = .daylight
                case .daylight: centerArt = .ink
                }
                update(keep: true)
            case "t": centerArt = .daylight; time = (time + 180) % 1440; update(keep: true)
            case "d": centerArt = .daylight; day += 1; update(keep: true)
            case "w": self.showWindows.toggle(); update(keep: true)
            case "q": NSApp.terminate(nil)
            default: return e
            }
            return nil
        }
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window,
            queue: .main
        ) { _ in MainActor.assumeIsolated { NSApp.terminate(nil) } }
        update()
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(dial)
        NSApp.activate()
    }

    private func select(viaPointer: Bool = false) {
        dial.select(session.selected, viaPointer: viaPointer)
        updateHint()
        if showWindows && session.selected == sampleIndex { dial.offerWindows(sampleWindows) }
    }

    private func updateHint() {
        hint.isHidden = !showWindows
        let app = source[sampleIndex].name
        hint.stringValue = localized(
            "Try ↑ ↓ or click the count on \(app). Return confirms. Esc closes this preview.",
            "选中 \(app) 后，按 ↑ ↓ 或点窗口数选择窗口。回车确认，Esc 关闭预览。")
    }

    func update(keep: Bool = false) {
        let subset = Array(source.prefix(sizes[index]))
        var history = AppHistory()
        history.reconcile(subset.map(\.id))
        history.activated(subset[sampleIndex].id)
        let selected = keep ? session.selected : sampleIndex
        session = SwitchSession(
            history: history, current: nil, shortEdge: 900, now: 0, preview: true, order: .fixed)
        session.select(selected)
        let diameter = session.layout.diameter
        let area = window.contentView?.bounds ?? .zero
        dial.ripples.frame = area
        dial.frame = NSRect(
            x: area.midX - diameter / 2, y: area.midY - diameter / 2, width: diameter, height: diameter)
        dial.show(
            items: subset, layout: session.layout, selected: selected,
            edition: Edition(day: day, minute: time), centerArt: centerArt)
        select()
        window.title =
            localized(
                "zOrbit Studio   ·   Tab Select    P Art    W Windows    S Size    T Time    D Date    Esc Close",
                "zOrbit 预览   ·   Tab 选应用    P 图案    W 窗口    S 尺寸    T 时间    D 日期    Esc 退出")
    }
}
