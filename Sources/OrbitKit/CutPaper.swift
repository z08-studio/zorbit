import AppKit
import OrbitCore

/// A cut-paper print in a unit square. Only the center moves. The ring,
/// caption and session controls live on the transparent plate above it.
@MainActor
package enum CutPaper {
    private static let gold = Ink(0xffcf8d)
    private static let shadow = Ink(0x170c0a)

    static func draw(_ g: CGContext, in rect: CGRect, shape: PaperShape, angle: CGFloat) {
        g.isolated {
            g.clipCircle(.init(x: rect.midX, y: rect.midY), rect.width / 2)
            layers(g, in: rect, shape: shape, angle: angle)
            surface(g, in: rect)
        }
    }

    /// A live dial masks this backing layer with Core Animation. No per-pixel
    /// clip mask or paper texture work is needed on the animation path.
    package static func layers(_ g: CGContext, in rect: CGRect, shape: PaperShape, angle: CGFloat) {
        g.isolated {
            g.translateBy(x: rect.minX, y: rect.minY)
            g.scaleBy(x: rect.width, y: rect.height)
            let light = CGPoint(x: 0.56 + 0.47 * sin(angle), y: -0.8 - 0.47 * cos(angle))
            let scale = abs(g.ctm.a)
            let offset = CGSize(width: -0.009 * scale * light.x, height: 0.009 * scale * light.y)

            g.setFillColor(Ink(0xffecd0).cg())
            g.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            let backing = shape.backing
            let amber = Ink(0xf7b675).cg()
            g.radial(
                [amber, amber, shadow.cg(0.22), shadow.cg(0)],
                center: CGPoint(x: backing.x, y: backing.y), radius: backing.radius * 1.042,
                at: [0, 0.957, 0.961, 1])

            let sun = shape.sun
            let point = CGPoint(x: sun.x, y: sun.y)
            g.isolated {
                g.clipCircle(point, sun.radius)
                g.radial(
                    [Ink(0xff631c).cg(), Ink(0xfd5412).cg(), Ink(0xd93c06).cg()],
                    center: point, radius: sun.radius, at: [0, 0.79, 1])
            }
            g.setStrokeColor(gold.cg(0.88))
            g.setLineWidth(0.0019)
            g.strokeEllipse(in: CGRect(center: point, radius: sun.radius))

            g.isolated {
                g.translateBy(x: shape.moon.x, y: shape.moon.y)
                g.rotate(by: -shape.hinge)
                fold(g, shape: shape, light: light, offset: offset, scale: scale)
            }
            ridges(g, shape: shape)
        }
    }

    static func surface(_ g: CGContext, in rect: CGRect) {
        g.interpolationQuality = .low
        g.draw(grain, in: rect)
    }

    /// Rotate the circular cap around its crease. As it passes edge-on,
    /// the underside becomes visible and throws a shadow onto the dark face.
    private static func fold(
        _ g: CGContext, shape: PaperShape, light: CGPoint, offset: CGSize, scale: Double
    ) {
        let radius = shape.moon.radius
        func point(_ angle: Double) -> CGPoint {
            CGPoint(x: radius * sin(angle), y: -radius * cos(angle))
        }
        func intersection(_ sign: Double) -> Double {
            var low = 0.0, high = Double.pi
            for _ in 0..<16 {
                let mid = (low + high) / 2
                let p = point(sign * mid)
                if p.y < shape.crease(p.x) { low = mid } else { high = mid }
            }
            return sign * high
        }
        let left = intersection(-1), right = intersection(1)
        let a = point(left), b = point(right)
        let midX = (a.x + b.x) / 2
        let control = CGPoint(x: midX, y: 2 * shape.crease(midX) - (a.y + b.y) / 2)
        let base = CGMutablePath()
        base.addArc(
            center: .zero, radius: radius, startAngle: right - .pi / 2,
            endAngle: left + 1.5 * .pi, clockwise: false)
        base.addQuadCurve(to: b, control: control)
        base.closeSubpath()
        let flap = CGMutablePath()
        flap.move(to: a)
        for i in 1...72 {
            let p = point(left + (right - left) * Double(i) / 72)
            let fold = shape.crease(p.x)
            flap.addLine(to: CGPoint(x: p.x, y: fold + (p.y - fold) * shape.projection))
        }
        flap.addQuadCurve(to: a, control: control)
        flap.closeSubpath()

        let blur = scale * (0.024 + shape.lift * 0.019)
        g.isolated {
            g.setShadow(offset: offset, blur: blur, color: shadow.cg(0.60))
            g.addPath(base)
            g.setFillColor(Ink(0x0d263e).cg())
            g.fillPath()
        }
        g.isolated {
            g.addPath(base)
            g.clip()
            g.linear(
                [Ink(0x142f4b).cg(), Ink(0x071b30).cg()],
                from: CGPoint(x: 0, y: -radius), to: CGPoint(x: 0, y: radius))
        }
        g.isolated {
            let facing = -light.x * sin(shape.hinge) - light.y * cos(shape.hinge)
            let face: Ink
            if shape.projection >= 0 {
                face = Ink(0x0f253b).mix(Ink(0x2c526b), max(0, facing * shape.lift) * 0.77)
            } else {
                face = Ink(0xac663b).mix(Ink(0xffcb8b), max(0, min(1, 0.56 + facing * 0.41)))
            }
            g.setShadow(offset: offset, blur: blur, color: shadow.cg(0.54))
            g.addPath(flap)
            g.setFillColor(face.cg())
            g.fillPath()
        }
        g.setLineWidth(0.0036)
        g.setStrokeColor(gold.cg())
        g.move(to: a)
        g.addQuadCurve(to: b, control: control)
        g.strokePath()
    }

    private static func ridges(_ g: CGContext, shape: PaperShape) {
        let colors = [Ink(0x407687), Ink(0x3e6082), Ink(0x2c4b6b), Ink(0x081d34)]
        let lines = colors.map { _ in CGMutablePath() }
        for i in 0...96 {
            let x = Double(i) / 96
            let y = shape.ridges(x)
            for (layer, path) in lines.enumerated() {
                let p = CGPoint(x: x, y: y[layer])
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
        }
        for (i, path) in lines.enumerated() {
            path.addLine(to: .init(x: 1, y: 1.1))
            path.addLine(to: .init(x: 0, y: 1.1))
            path.closeSubpath()
            // A narrow band of contact shadow follows each cut without blurring a full sheet.
            g.isolated {
                g.translateBy(x: 0, y: -0.009 - 0.003 * shape.movement)
                g.setFillColor(shadow.cg(0.14))
                g.addPath(path)
                g.fillPath()
            }
            g.setFillColor(colors[i].cg())
            g.addPath(path)
            g.fillPath()
            g.setLineWidth(0.0017)
            g.setStrokeColor(Ink(0xfff6dd).cg(i == 3 ? 0.27 : 0.56 + 0.16 * shape.movement))
            g.addPath(path)
            g.strokePath()
        }
        g.linear(
            [Ink(0x000817).cg(0), Ink(0x000817).cg(0.41)],
            from: .init(x: 0, y: 0.65), to: .init(x: 0, y: 0.98))
    }

    /// Cache both the fibers and edge shadow as a premultiplied overlay.
    /// Compositing this avoids recomputing the lighting for every pixel on each frame.
    private static let grain: CGImage = {
        let side = 512
        var noise = Variation("zOrbit paper grain")
        var pixels = [UInt32](repeating: 0, count: side * side)
        for i in pixels.indices {
            let x = Double(i % side) / Double(side) - 0.5
            let y = Double(i / side) / Double(side) - 0.5
            let edge = max(0, min(1, (x * x + y * y - 0.216) * 29))
            let fiber = noise.between(-16, 8)
            let ink = UInt32(max(0, fiber))
            let alpha = UInt32(abs(fiber) + 73 * edge * edge)
            pixels[i] = alpha << 24 | ink * 0x010101
        }
        let provider = CGDataProvider(data: pixels.withUnsafeBytes { Data($0) } as CFData)!
        return CGImage(
            width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }()
}
