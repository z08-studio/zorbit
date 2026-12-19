import AppKit
import OrbitCore

/// The landscape changes once a minute. Selection ink is printed as a separate pass.
@MainActor
final class Artwork {
    private struct Key: Equatable {
        let edition: Edition
        let pixels: Int
    }
    private var lastKey: Key?
    private var plate: NSImage?
    private var grainDay: Int?
    private var grain: CGImage?

    func printLayer(_ edition: Edition, diameter: CGFloat, scale: CGFloat) -> NSImage {
        let pixels = max(1, Int((diameter * scale).rounded(.up)))
        let key = Key(edition: edition, pixels: pixels)
        if lastKey == key, let plate { return plate }
        let image = Raster.image(size: CGSize(width: diameter, height: diameter), scale: scale) { g in
            g.scaleBy(x: diameter / 400, y: diameter / 400)
            landscape(g, edition: edition)
        }
        lastKey = key
        plate = image
        return image
    }

    private func landscape(_ g: CGContext, edition: Edition) {
        let light = edition.light
        var seed = edition.seed
        var sun = CGPoint(x: seed.between(130, 269), y: light.elevation * 400 + seed.between(-8, 8))
        var sunRadius = seed.between(78, 104)
        switch edition.composition {
        case .ridge: break
        case .inlet:
            sunRadius *= 0.76
            sun.y = min(197, sun.y - 8)
        case .eclipse:
            sunRadius *= 1.23
            sun.x = 200 + (sun.x - 200) * 0.53
            sun.y = max(156, sun.y - 24)
        }
        let horizon = seed.between(205, 233)
        let base = CGRect(x: 0, y: 0, width: 400, height: 400)
        let center = CGPoint(x: 200, y: 200)
        g.clipCircle(center, 200)
        g.linear(
            [light.zenith.cg(), light.zenith.mix(light.horizon, 0.25).cg(), light.horizon.cg()],
            from: .zero, to: CGPoint(x: 15, y: 285), at: [0, 0.38, 1])
        g.radial([light.sun.cg(0.26), light.sun.cg(0)], center: sun, radius: 180)
        // A strip of reflected foil opposite the disc. Vary it once per day.
        if edition.composition == .ridge {
            g.isolated {
                if sun.x < 200 { g.translateBy(x: 400, y: 0); g.scaleBy(x: -1, y: 1) }
                let upper = CGPoint(x: seed.between(136, 260), y: seed.between(15, 50))
                let foot = seed.between(146, 224)
                g.move(to: CGPoint(x: -24, y: foot + 65))
                g.addQuadCurve(to: upper, control: CGPoint(x: 20, y: upper.y + 30))
                g.addQuadCurve(to: CGPoint(x: -24, y: foot - 9), control: CGPoint(x: 50, y: upper.y + 11))
                g.closePath()
                g.clip()
                g.linear(
                    [light.foil.cg(0.72), light.foil.cg(0.22)], from: .init(x: 20, y: 70),
                    to: upper)
            }
        }
        g.isolated {
            g.clipCircle(sun, sunRadius)
            g.linear(
                [
                    light.sun.mix(light.zenith, 0.13).cg(), light.sun.cg(),
                    light.sun.mix(light.foil, 0.38).cg(),
                ],
                from: CGPoint(x: sun.x, y: sun.y - sunRadius),
                to: CGPoint(x: sun.x - 20, y: sun.y + sunRadius))
        }

        // Three continuous paper cuts. The lower cut reserves a quiet bed for the title.
        func hill(
            _ start: CGFloat, _ first: CGPoint, _ second: CGPoint, _ end: CGFloat,
            _ ink: Ink, _ fade: Ink
        ) {
            g.isolated {
                g.move(to: CGPoint(x: -10, y: start))
                g.addCurve(to: CGPoint(x: 410, y: end), control1: first, control2: second)
                g.addLine(to: CGPoint(x: 410, y: 410))
                g.addLine(to: CGPoint(x: -10, y: 410))
                g.closePath()
                g.clip()
                g.linear(
                    [ink.cg(), fade.cg()], from: CGPoint(x: 178, y: min(start, end) - 10),
                    to: CGPoint(x: 180, y: 350))
            }
        }
        switch edition.composition {
        case .ridge:
            hill(
                horizon + 61, CGPoint(x: 136, y: horizon + 86),
                CGPoint(x: 240, y: horizon - 35), horizon - 5,
                light.distant, light.near)
            hill(
                horizon - 5, CGPoint(x: 118, y: horizon - seed.between(28, 71)),
                CGPoint(x: 205, y: horizon + 65), horizon + 44,
                light.near.mix(light.distant, 0.17), light.distant.mix(light.zenith, 0.34))
        case .inlet:
            let line = horizon - 7
            let water = light.distant.mix(Ink(0x174e6d), 0.33)
            g.isolated {
                g.clip(to: CGRect(x: 0, y: line, width: 400, height: 220))
                g.linear(
                    [water.mix(light.foil, 0.24).cg(), light.near.cg()],
                    from: CGPoint(x: 150, y: line), to: CGPoint(x: 150, y: line + 84))
                for n in 0..<12 {
                    let depth = Double(n) / 12
                    let width = (1.0 - 0.64 * depth) * sunRadius * seed.between(0.56, 1.46)
                    let x = sun.x + seed.between(-12, 12)
                    g.setFillColor(light.sun.mix(light.foil, 0.42).cg(0.92 - 0.56 * depth))
                    g.fill(
                        CGRect(
                            x: x - width * 0.5, y: line + depth * 72, width: width,
                            height: seed.between(1.2, 3.2)))
                }
            }
            // Two headlands leave a narrow opening for the reflection.
            g.setFillColor(light.distant.mix(light.near, 0.42).cg())
            g.move(to: CGPoint(x: 0, y: line - 41))
            g.addQuadCurve(
                to: CGPoint(x: sun.x - 40, y: line + 4),
                control: CGPoint(x: 52, y: line - 26))
            g.addLine(to: CGPoint(x: 0, y: line + 5)); g.fillPath()
            g.move(to: CGPoint(x: 400, y: line - 68))
            g.addCurve(
                to: CGPoint(x: sun.x + 42, y: line + 12),
                control1: CGPoint(x: 334, y: line - 64), control2: CGPoint(x: 338, y: line + 4))
            g.addLine(to: CGPoint(x: 400, y: line + 12)); g.fillPath()
        case .eclipse:
            let side: CGFloat = sun.x > 200 ? 1 : -1
            let darkCenter = CGPoint(
                x: sun.x + side * sunRadius * 0.41,
                y: sun.y - sunRadius * 0.25)
            g.isolated {
                g.clipCircle(darkCenter, sunRadius * 0.88)
                g.linear(
                    [light.near.cg(), light.zenith.mix(light.distant, 0.26).cg()],
                    from: .zero, to: CGPoint(x: 164, y: 254))
            }
            g.isolated {
                g.translateBy(x: 200, y: 174)
                g.rotate(by: -0.33 * side)
                g.setLineWidth(1.1)
                g.setStrokeColor(light.foil.cg(0.7))
                g.strokeEllipse(in: CGRect(x: -205, y: -66, width: 410, height: 132))
            }
            hill(
                259, CGPoint(x: 121, y: horizon + 78), CGPoint(x: 223, y: horizon + 28),
                horizon - 56, light.distant, light.near)
            hill(
                168, CGPoint(x: 84, y: 288), CGPoint(x: 286, y: 229), 332,
                light.near, light.distant)
        }
        hill(
            338, CGPoint(x: 211, y: seed.between(227, 277)),
            CGPoint(x: 167, y: 266), 337,
            light.near.mix(Ink(0x051421), 0.47), Ink(0x08121f))
        g.isolated {
            g.setBlendMode(.softLight)
            g.setAlpha(0.275)
            g.interpolationQuality = .none
            g.draw(texture(edition), in: base)
        }
        g.radial(
            [Ink(0x030710).cg(0), Ink(0x030710).cg(0), Ink(0x030710).cg(0.17)],
            center: center, radius: 202)
    }

    private func texture(_ edition: Edition) -> CGImage {
        if grainDay == edition.day, let grain { return grain }
        var seed = edition.seed
        let side = 528
        var table = [UInt8](repeating: 0, count: side * side)
        for i in table.indices { table[i] = UInt8(seed.unit() * 255) }
        let provider = CGDataProvider(data: Data(table) as CFData)!
        let image = CGImage(
            width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8,
            bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false,
            intent: .defaultIntent)!
        grain = image
        grainDay = edition.day
        return image
    }

    func printMark(_ g: CGContext, item: OrbitItem, center: CGPoint, radius: CGFloat, angle: CGFloat) {
        var seed = Variation(item.id)
        g.isolated {
            g.clipCircle(center, radius)
            g.translateBy(x: center.x, y: center.y)
            g.rotate(by: angle)
            // A restrained second ink, with the plate spacing determined by the application.
            g.radial(
                [item.color.cg(0.46), item.color.cg(0.11), item.color.cg(0)],
                center: CGPoint(x: 0, y: -radius), radius: radius * 0.85)
            let tilt = seed.between(-0.19, 0.19)
            let spacing = seed.between(1.8, 3.2)
            let count = Int(seed.between(2, 6))
            for i in 0..<count {
                let r = radius * 1.27 - CGFloat(i) * spacing
                g.setStrokeColor(item.color.mix(Ink(0xfff0cf), 0.54).cg(0.45 - 0.06 * CGFloat(i)))
                g.setLineWidth(0.6)
                g.addArc(
                    center: CGPoint(x: tilt * radius, y: radius * 0.37), radius: r,
                    startAngle: -.pi / 2 - 0.54, endAngle: -.pi / 2 + 0.54, clockwise: false)
                g.strokePath()
            }
        }
    }
}
