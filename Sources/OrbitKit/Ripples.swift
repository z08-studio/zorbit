import AppKit
import OrbitCore

/// Distances are points on the 380 pt dial. The two waves run at quarter speed
/// independently of the light that follows the selected app.
struct Ripple {
    static let referenceRadius = 190.0
    static let pair = [
        Ripple(delay: 0.360, duration: 1.600, travel: 33.5, strength: 0.61),
        Ripple(delay: 0.584, duration: 1.436, travel: 21.7, strength: 1),
    ]
    let delay, duration, travel, strength: Double

    func sample(at time: TimeInterval) -> (radius: Double, opacity: Double) {
        func smooth(_ value: Double) -> Double {
            let t = min(1, max(0, value))
            return t * t * (3 - 2 * t)
        }
        let p = min(1, max(0, (time - delay) / duration))
        let radius = Self.referenceRadius + 2 + travel * p * (2 - p)
        let envelope = smooth(p / 0.237) * (1 - smooth((p - 0.31) / 0.69))
        return (radius, envelope * strength / 1.5)
    }

    /// Sample the easing curves once. Core Animation interpolates the points
    /// at the display's refresh rate, without waking the dial's display link.
    @MainActor
    func animation() -> CAAnimationGroup {
        let end = delay + duration
        let samples = (0...100).map { sample(at: end * Double($0) / 100) }
        let scale = CAKeyframeAnimation(keyPath: "transform.scale")
        scale.values = samples.map { $0.radius / WaterRelief.radius }
        let opacity = CAKeyframeAnimation(keyPath: "opacity")
        opacity.values = samples.map(\.opacity)
        scale.duration = end
        opacity.duration = end
        let group = CAAnimationGroup()
        group.animations = [scale, opacity]
        group.duration = end
        return group
    }
}

/// One transparent texture shared by the two layers. A broad trough sits just
/// inside a narrow lit lip. Areas either side leave the desktop untouched.
private enum WaterRelief {
    static let radius = 207.0
    static let side = 424.0
    private static let day = texture(dark: false)
    private static let night = texture(dark: true)

    static func image(dark: Bool) -> CGImage { dark ? night : day }

    private static func texture(dark: Bool) -> CGImage {
        let pixels = Int(side) * 3
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let g = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.translateBy(x: CGFloat(pixels) / 2, y: CGFloat(pixels) / 2)
        g.scaleBy(x: 3, y: -3)
        let profile: [(CGFloat, CGFloat)] = [
            (-9, 0), (-7.3, -0.025), (-5.3, -0.102), (-3.85, -0.194), (-2.85, -0.315),
            (-2.14, -0.46), (-1.4, -0.69), (-1.03, -1), (-0.69, -0.77), (-0.36, -0.11),
            (-0.32, 0), (0.03, 0.93), (0.38, 1), (0.77, 0.66), (1.18, 0.28), (1.72, 0.07), (2.5, 0),
        ]
        let lip = dark ? Ink(0xfee1b7) : Ink(0xffffff)
        let trough = dark ? Ink(0x04070c) : Ink(0x835c37)
        let colors = profile.map { _, a in
            a > 0 ? lip.cg(a * (dark ? 0.68 : 1)) : trough.cg(-a * (dark ? 0.85 : 0.58))
        }
        let gradient = CGGradient(
            colorsSpace: space, colors: colors as CFArray,
            locations: profile.map { ($0.0 + 9) / 11.5 })!
        g.drawRadialGradient(
            gradient, startCenter: .zero, startRadius: radius - 9,
            endCenter: .zero, endRadius: radius + 2.5, options: [])
        // Light from the upper left, with no displacement of the wave center.
        g.setBlendMode(.destinationIn)
        g.linear(
            [lip.cg(), lip.cg(0.83)], from: CGPoint(x: -104, y: -180), to: CGPoint(x: 104, y: 180))
        return g.makeImage()!
    }
}

/// A sibling of the masked glass, never an input or accessibility target.
@MainActor
package final class RippleView: NSView {
    // At the largest 520 pt dial the last visible edge reaches 52.4 pt out.
    package static let padding: CGFloat = 56
    private static let animationKey = "ripple"
    private static let animations = Ripple.pair.map { $0.animation() }
    private let crests = Ripple.pair.map { _ in CALayer() }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(false)
        wantsLayer = true
        for crest in crests {
            crest.opacity = 0
            layer?.addSublayer(crest)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    package override func hitTest(_ point: NSPoint) -> NSView? { nil }

    package override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NSWorkspace.shared.notificationCenter
        let name = NSWorkspace.accessibilityDisplayOptionsDidChangeNotification
        center.removeObserver(self, name: name, object: nil)
        guard window != nil else { stop(); return }
        center.addObserver(self, selector: #selector(accessibilityChanged), name: name, object: nil)
    }

    @objc private func accessibilityChanged() {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { stop() }
    }

    private var isDark: Bool { effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }

    func prepare() {
        let dark = isDark
        DispatchQueue.global(qos: .utility).async {
            _ = WaterRelief.image(dark: dark)
        }
    }

    func play(radius: CGFloat, reduceMotion: Bool) {
        guard !reduceMotion else { stop(); return }
        let texture = WaterRelief.image(dark: isDark)
        let side = WaterRelief.side * radius / Ripple.referenceRadius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (crest, animation) in zip(crests, Self.animations) {
            crest.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            crest.position = CGPoint(x: bounds.midX, y: bounds.midY)
            crest.contents = texture
            // A new selection replaces the previous pair, even during key repeat.
            crest.add(animation, forKey: Self.animationKey)
        }
        CATransaction.commit()
    }

    func stop() {
        for crest in crests { crest.removeAnimation(forKey: Self.animationKey) }
    }
}
