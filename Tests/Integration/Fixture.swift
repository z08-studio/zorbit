// Standalone local foreground windows for input testing. Never built into the product.
import AppKit

final class Board: NSView {
    let warm: Bool
    init(warm: Bool, frame: CGRect) {
        self.warm = warm
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let colors =
            warm
            ? [
                NSColor(srgbRed: 0.90, green: 0.66, blue: 0.49, alpha: 1),
                NSColor(srgbRed: 0.56, green: 0.30, blue: 0.30, alpha: 1),
            ]
            : [
                NSColor(srgbRed: 0.21, green: 0.38, blue: 0.46, alpha: 1),
                NSColor(srgbRed: 0.03, green: 0.10, blue: 0.16, alpha: 1),
            ]
        NSGradient(colors: colors)?.draw(in: bounds, angle: 86)
        let w = bounds.width, h = bounds.height
        NSColor.white.withAlphaComponent(0.10).setFill()
        NSBezierPath(ovalIn: CGRect(x: w * 0.43, y: -h * 0.65, width: w * 0.99, height: w * 0.99)).fill()
        for i in 0..<3 {
            let t = CGFloat(i)
            let path = NSBezierPath()
            path.move(to: CGPoint(x: 0, y: h * (0.52 + t * 0.09)))
            path.curve(
                to: CGPoint(x: w, y: h * (0.42 + t * 0.14)),
                controlPoint1: CGPoint(x: w * 0.42, y: h * (0.19 + 0.19 * t)),
                controlPoint2: CGPoint(x: w * 0.67, y: h * (1.07 - 0.08 * t)))
            path.line(to: CGPoint(x: w, y: h))
            path.line(to: CGPoint(x: 0, y: h))
            path.close()
            NSColor.black.withAlphaComponent(0.09 + 0.032 * t).setFill()
            path.fill()
        }
        let name = ProcessInfo.processInfo.processName as NSString
        let label: NSString = "zOrbit    /    Test window"
        let dim = NSColor.white.withAlphaComponent(0.85)
        label.draw(
            at: NSPoint(x: 95, y: 88),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 14, weight: .medium),
                .foregroundColor: dim,
            ])
        name.draw(
            at: NSPoint(x: 91, y: 110),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 46, weight: .semibold),
                .foregroundColor: NSColor.white,
            ])
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
if Bundle.main.bundleIdentifier?.hasPrefix("studio.z08.zorbit.test.orbit") == true {
    // The numbered roster apps participate in the Dock and NSWorkspace,
    // but never request the foreground or create windows.
    DispatchQueue.main.asyncAfter(deadline: .now() + 60) { NSApp.terminate(nil) }
    app.run()
    exit(0)
}
let frame = NSScreen.main!.visibleFrame
let rect = NSRect(x: frame.midX - 560, y: frame.midY - 380, width: 1120, height: 760)
let win = NSWindow(
    contentRect: rect, styleMask: [.titled, .closable, .fullSizeContentView],
    backing: .buffered, defer: false)
let warm = ["Dune", "Ember"].contains(ProcessInfo.processInfo.processName)
win.title = ProcessInfo.processInfo.processName
win.titleVisibility = .hidden
win.titlebarAppearsTransparent = true
win.isReleasedWhenClosed = false
win.contentView = Board(warm: warm, frame: NSRect(origin: .zero, size: rect.size))
win.setFrame(rect, display: true)
win.makeKeyAndOrderFront(nil)
app.activate()
let observed = NotificationCenter.default.addObserver(
    forName: NSWindow.willCloseNotification,
    object: win, queue: .main
) { _ in
    MainActor.assumeIsolated { NSApp.terminate(nil) }
}
app.run()
