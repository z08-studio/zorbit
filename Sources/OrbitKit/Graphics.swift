import AppKit
import OrbitCore

extension Ink {
    func cg(_ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

extension CGRect {
    init(center: CGPoint, radius: CGFloat) {
        self.init(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    }
}

extension CGContext {
    func isolated(_ operation: () -> Void) {
        saveGState()
        operation()
        restoreGState()
    }

    func linear(_ colors: [CGColor], from: CGPoint, to: CGPoint, at stops: [CGFloat]? = nil) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard
            let gradient = CGGradient(
                colorsSpace: space, colors: colors as CFArray,
                locations: stops)
        else { return }
        drawLinearGradient(
            gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func radial(_ colors: [CGColor], center: CGPoint, radius: CGFloat, at stops: [CGFloat]? = nil) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard
            let gradient = CGGradient(
                colorsSpace: space, colors: colors as CFArray,
                locations: stops)
        else { return }
        drawRadialGradient(
            gradient, startCenter: center, startRadius: 0,
            endCenter: center, endRadius: radius, options: [])
    }

    func fillCircle(_ center: CGPoint, _ radius: CGFloat, _ color: CGColor) {
        setFillColor(color)
        fillEllipse(in: CGRect(center: center, radius: radius))
    }

    func clipCircle(_ center: CGPoint, _ radius: CGFloat) {
        addEllipse(in: CGRect(center: center, radius: radius))
        clip()
    }

    /// A lens whose two arcs meet at the tips. Angle 0 points to twelve o'clock.
    func crescent(
        at center: CGPoint, angle: CGFloat, radius: CGFloat, halfAngle: CGFloat,
        depth: CGFloat, color: CGColor
    ) {
        isolated {
            translateBy(x: center.x, y: center.y)
            rotate(by: angle)
            let x = sin(halfAngle) * radius
            let y = -cos(halfAngle) * radius
            let c = y + (-radius + depth - y) * 4 / 3
            move(to: CGPoint(x: -x, y: y))
            addArc(
                center: .zero, radius: radius, startAngle: -.pi / 2 - halfAngle,
                endAngle: -.pi / 2 + halfAngle, clockwise: false)
            addCurve(
                to: CGPoint(x: -x, y: y), control1: CGPoint(x: x * 0.34, y: c),
                control2: CGPoint(x: -x * 0.34, y: c))
            closePath()
            setFillColor(color)
            fillPath()
        }
    }
}

/// Draw at an explicit scale instead of depending on the main screen's backing factor.
@MainActor
public enum Raster {
    public static func image(size: CGSize, scale: CGFloat = 2, draw: (CGContext) -> Void) -> NSImage {
        let w = Int(ceil(size.width * scale)), h = Int(ceil(size.height * scale))
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: CGFloat(h))
        context.scaleBy(x: CGFloat(w) / size.width, y: -CGFloat(h) / size.height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw(context)
        NSGraphicsContext.restoreGraphicsState()
        return NSImage(cgImage: context.makeImage()!, size: size)
    }

    public static func png(_ image: NSImage) throws -> Data {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
            let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}

@MainActor
public struct OrbitItem {
    public let id: String
    public let name: String
    public let icon: NSImage
    public let color: Ink
    public init(id: String, name: String, icon: NSImage) {
        self.id = id
        self.name = name
        self.icon = icon
        self.color = Self.pigment(in: icon)
    }

    // Select a saturated hue rather than averaging a white border with the entire glyph.
    private static func pigment(in image: NSImage) -> Ink {
        let neutral = Ink(0xeee1c9)
        let side = 14
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
            let rgb = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8,
                bytesPerRow: side * 4, space: rgb,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let data = context.data?.assumingMemoryBound(to: UInt8.self)
        else { return neutral }
        context.interpolationQuality = .high
        context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
        var best = neutral, bestScore = 0.12
        for i in 0..<(side * side) where data[i * 4 + 3] > 222 {
            let r = Double(data[i * 4]) / 255
            let g = Double(data[i * 4 + 1]) / 255
            let b = Double(data[i * 4 + 2]) / 255
            let score = (max(r, g, b) - min(r, g, b)) * (0.6 + max(r, g, b) * 0.4)
            if score > bestScore {
                bestScore = score
                best = Ink(r, g, b).mix(neutral, 0.27)
            }
        }
        return best
    }
}
