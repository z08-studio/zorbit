import AppKit
import OrbitCore
import Testing
@testable import OrbitKit

@Test("Two outward crests follow the slow preview and then disappear")
@MainActor
func slowRipples() throws {
    #expect(Ripple.pair.count == 2)
    let leading = Ripple.pair[0], trailing = Ripple.pair[1]
    #expect(leading.sample(at: 0.36).opacity == 0)
    #expect(leading.sample(at: 0.50).opacity > 0)
    #expect(trailing.sample(at: 0.50).opacity == 0)
    #expect(abs(leading.sample(at: 1).radius - 213.44) < 0.01)
    #expect(abs(trailing.sample(at: 1).radius - 202.75) < 0.02)
    #expect(abs(trailing.sample(at: 1).opacity - 2.0 / 3) < 0.01)
    let large = OrbitLayout(count: 30, shortEdge: 900)
    for ripple in Ripple.pair {
        var last = 0.0
        for i in 0...220 {
            let sample = ripple.sample(at: Double(i) / 100)
            #expect(sample.radius >= last - 0.000001)
            #expect((0...1).contains(sample.opacity))
            last = sample.radius
        }
        #expect((last + 2.5) * large.radius / Ripple.referenceRadius < large.radius + RippleView.padding)
        #expect(ripple.sample(at: 2.02).opacity == 0)
        #expect(ripple.sample(at: 10).opacity == 0)
    }
}

@Test("Ripple layers replace rather than accumulate and never capture input")
@MainActor
func rippleLifecycle() throws {
    _ = NSApplication.shared
    let view = RippleView(frame: NSRect(x: 0, y: 0, width: 492, height: 492))
    #expect(view.hitTest(CGPoint(x: 3, y: 246)) == nil)
    for i in 0..<30 { view.play(radius: i == 29 ? 190 : 141, reduceMotion: false) }
    let layers = try #require(view.layer?.sublayers)
    #expect(layers.count == 2)
    for (crest, wave) in zip(layers, Ripple.pair) {
        #expect(crest.position == CGPoint(x: 246, y: 246))
        #expect(crest.contents != nil)
        #expect(crest.opacity == 0)
        #expect(crest.animationKeys() == ["ripple"])
        let motion = try #require(crest.animation(forKey: "ripple") as? CAAnimationGroup)
        #expect(motion.duration == wave.delay + wave.duration)
        #expect(motion.isRemovedOnCompletion)
        let curves = try #require(motion.animations as? [CAKeyframeAnimation])
        let opacity = try #require(curves.first { $0.keyPath == "opacity" }?.values as? [Double])
        #expect(opacity.first == 0)
        #expect(opacity.last == 0)
        #expect(opacity.max() ?? 0 > 0.35)
    }
    view.play(radius: 190, reduceMotion: true)
    #expect(layers.allSatisfy { $0.animationKeys()?.isEmpty != false })
}

@Test("Removing the dial from its panel immediately cancels both ripples")
@MainActor
func detachedRipples() throws {
    _ = NSApplication.shared
    let frame = CGRect(x: 0, y: 0, width: 492, height: 492)
    let panel = NSPanel(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    let water = RippleView(frame: frame)
    panel.contentView?.addSubview(water)
    water.play(radius: 190, reduceMotion: false)
    let crests = try #require(water.layer?.sublayers)
    #expect(crests.count == 2)
    #expect(crests.allSatisfy { $0.animation(forKey: "ripple") != nil })
    water.removeFromSuperview()
    #expect(crests.allSatisfy { $0.animation(forKey: "ripple") == nil })
}
