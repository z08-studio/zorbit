import AppKit
import OrbitCore
import OrbitKit

/// Interactive, local design study. No global shortcut and no application activation.
@MainActor
final class Preview {
    private let dial = DialView()
    private let window: NSWindow
    private let source: [OrbitItem]
    private var session: SwitchSession!
    private var index = 1
    private var time = 1120
    private var day = 20261218
    private var keys: Any?
    private let sizes = [3, 12, 30]

    init(_ source: [OrbitItem]) {
        self.source = source
        NSApp.setActivationPolicy(.regular)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 610),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = NSColor(srgbRed: 0.18, green: 0.26, blue: 0.29, alpha: 1)
        window.contentView?.addSubview(dial)
        dial.onSelect = { [weak self] i in
            self?.session.select(i); self?.dial.select(i, viaPointer: true)
        }
        dial.onStep = { [weak self] step in
            guard let self else { return }
            session.step(step)
            dial.select(session.selected)
        }
        dial.onPage = { [weak self] delta in
            guard let self else { return }
            session.turnPage(delta)
            dial.select(session.selected)
        }
        dial.onCancel = { NSApp.terminate(nil) }
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            switch e.charactersIgnoringModifiers {
            case "s": index = (index + 1) % sizes.count; update()
            case "t": time = (time + 180) % 1440; update(keep: true)
            case "d": day += 1; update(keep: true)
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

    func update(keep: Bool = false) {
        let subset = Array(source.prefix(sizes[index]))
        var history = AppHistory()
        history.reconcile(subset.map(\.id))
        history.activated(subset[2].id)
        let selected = keep ? session.selected : 2
        session = SwitchSession(
            history: history, current: nil, shortEdge: 900, now: 0, preview: true, order: .fixed)
        session.select(selected)
        let diameter = session.layout.diameter
        dial.frame = NSRect(
            x: (760 - diameter) / 2, y: (610 - diameter) / 2, width: diameter, height: diameter)
        dial.show(
            items: subset, layout: session.layout, selected: selected,
            edition: Edition(day: day, minute: time))
        window.title =
            "zOrbit Studio   ·   Tab  Select      S  Size      T  Time      D  Date      Esc  Close"
    }
}
