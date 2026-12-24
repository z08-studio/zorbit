import AppKit
import ImageIO
import OrbitCore

/// Unlabelled paper sheets. All icons, titles, highlights and session controls
/// are still drawn live, at the current dial size.
final class InkMountains {
    static let ivory = Ink(0xfffcf0)
    static let foil = Ink(0xffdfa6)
    static let shadow = Ink(0x041523)
    private static let paper = load("InkPaper")
    private static let landscape = load("Dawn")

    private static func load(_ name: String) -> CGImage {
        guard let url = Bundle.module.url(forResource: name, withExtension: "png"),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(
                source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { preconditionFailure("Missing ink artwork: \(name)") }
        return image
    }

    static func prepare() {
        // Avoid PNG decoding on the first hotkey press.
        DispatchQueue.global(qos: .utility).async {
            _ = paper
            _ = landscape
        }
    }

    private static func draw(_ image: CGImage, in rect: CGRect, on g: CGContext) {
        g.isolated {
            g.translateBy(x: rect.minX, y: rect.maxY)
            g.scaleBy(x: 1, y: -1)
            g.interpolationQuality = .high
            g.draw(image, in: CGRect(origin: .zero, size: rect.size))
        }
    }

    static func drawPrint(_ g: CGContext, in rect: CGRect) {
        draw(landscape, in: rect.insetBy(dx: -0.5, dy: -0.5), on: g)
    }

    /// When the count moves the app name up over the river, carry the blue
    /// foreground up behind the letters without dimming the paper sky.
    static func shadeTitle(
        _ g: CGContext, center: CGPoint, y: CGFloat, radius: CGFloat, highContrast: Bool
    ) {
        let blue = Ink(0x032238)
        let depth: CGFloat = highContrast ? 0.94 : 0.75
        g.linear(
            [blue.cg(0), blue.cg(depth * 0.24), blue.cg(depth), blue.cg(depth), blue.cg(0.1)],
            from: CGPoint(x: center.x, y: y - radius * 0.56),
            to: CGPoint(x: center.x, y: y + radius * 0.45), at: [0, 0.22, 0.47, 0.69, 1])
    }

    static func drawPaper(_ g: CGContext, center: CGPoint, radius: CGFloat) {
        g.isolated {
            g.clipCircle(center, radius)
            draw(paper, in: CGRect(center: center, radius: radius), on: g)
        }
    }

    private struct Key: Equatable {
        let diameter, core, scale: CGFloat
        let highContrast: Bool
    }
    @MainActor private var cache: (key: Key, image: NSImage)?

    /// Only the last dial size is retained. Changing selection reuses the
    /// resampled paper, landscape and shadows without caching any user data.
    @MainActor
    private func plate(layout: OrbitLayout, scale: CGFloat, highContrast: Bool) -> NSImage {
        let key = Key(diameter: layout.diameter, core: layout.core, scale: scale, highContrast: highContrast)
        if let cache, cache.key == key { return cache.image }
        let center = layout.center
        let rect = CGRect(center: center, radius: layout.radius)
        let image = Raster.image(size: rect.size, scale: scale) { g in
            Self.drawPaper(g, center: center, radius: layout.radius)
            g.isolated {
                g.clipCircle(center, layout.radius)
                if highContrast {
                    g.setFillColor(Self.shadow.cg(0.40))
                    g.fill(rect)
                }
                g.setLineWidth(highContrast ? 3.2 : 1.04)
                g.setStrokeColor(highContrast ? NSColor.white.cgColor : Self.foil.cg(0.49))
                g.strokeEllipse(in: rect)
            }
            g.isolated {
                g.setShadow(offset: .init(width: 0, height: -0.65), blur: 4.6, color: Self.shadow.cg(0.44))
                g.fillCircle(center, layout.core, Self.shadow.cg())
            }
            g.clipCircle(center, layout.core)
            Self.drawPrint(g, in: CGRect(center: center, radius: layout.core))
        }
        cache = (key, image)
        return image
    }

    @MainActor
    func draw(
        _ g: CGContext, layout: OrbitLayout, selected: Int, pigment: Ink, scale: CGFloat,
        highContrast: Bool
    ) {
        let center = layout.center, r = layout.core
        let rect = CGRect(center: center, radius: layout.radius)
        plate(layout: layout, scale: scale, highContrast: highContrast).draw(
            in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        if !highContrast {
            g.isolated {
                g.addEllipse(in: rect.insetBy(dx: 0.55, dy: 0.55))
                g.addEllipse(in: CGRect(center: center, radius: r + 0.5))
                g.clip(using: .evenOdd)
                let dye = pigment.mix(Self.ivory, 0.19)
                g.radial(
                    [dye.cg(0.24), dye.cg(0.108), dye.cg(0)],
                    center: layout.position(of: selected), radius: layout.rimWidth, at: [0, 0.45, 1])
            }
        }
    }
}
