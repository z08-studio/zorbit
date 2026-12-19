import AppKit
import OrbitKit
import OrbitCore

/// Controlled comparisons. The stock background and sampled apps are only
/// used by this developer tool and are never included in the shipped utility.
@MainActor
struct Studies {
    let items: [OrbitItem]
    let layout = OrbitLayout(count: 12, shortEdge: 900)
    let edition = Edition(day: 20261218, minute: 18 * 60 + 40)

    private func ink(_ code: Int, _ opacity: CGFloat = 1) -> CGColor {
        .init(
            srgbRed: CGFloat((code >> 16) & 255) / 255,
            green: CGFloat((code >> 8) & 255) / 255, blue: CGFloat(code & 255) / 255, alpha: opacity)
    }

    private func etching(_ g: CGContext, _ rect: CGRect, _ angle: CGFloat) {
        g.setFillColor(ink(0x122430))
        g.fill(rect)
        g.translateBy(x: rect.midX, y: rect.midY)
        g.rotate(by: angle - .pi / 2)
        let r = rect.width / 2
        for i in 0..<45 {
            let k = CGFloat(i) / 44
            g.saveGState()
            g.translateBy(x: r * 0.86, y: 0)
            g.rotate(by: (k - 0.5) * 0.86)
            let w = (1.83 + 0.24 * cos(3.5 * k)) * r
            let h = (0.62 + 0.38 * k) * r
            g.setLineWidth(0.55)
            g.setStrokeColor(ink(0xffddb3, 0.28 + 0.33 * k))
            g.strokeEllipse(in: CGRect(x: -w, y: -h / 2, width: w, height: h))
            g.restoreGState()
        }
        let shimmer = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
            colors: [ink(0xffdfb5, 0.9), ink(0xffd4a4, 0)] as CFArray,
            locations: nil)!
        let target = CGPoint(x: r * 0.86, y: 0)
        g.drawRadialGradient(
            shimmer, startCenter: target, startRadius: 0, endCenter: target,
            endRadius: r * 0.62, options: [])
    }

    private func lens(_ g: CGContext, _ rect: CGRect, _ angle: CGFloat) {
        let p = CGPoint(x: rect.midX, y: rect.midY)
        let r = rect.width / 2
        let colors = [ink(0x263f57), ink(0x132032), ink(0x080f1b), ink(0x345d6e)]
        let lens = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
            colors: colors as CFArray, locations: [0, 0.56, 0.92, 1])!
        g.drawRadialGradient(lens, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
        let target = CGPoint(x: p.x + r * sin(angle), y: p.y - r * cos(angle))
        let prism = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
            colors: [ink(0xfffcde), ink(0x90dbe8, 0.73), ink(0x83b4df, 0)] as CFArray,
            locations: nil)!
        g.drawRadialGradient(
            prism, startCenter: target, startRadius: 0, endCenter: target,
            endRadius: r * 0.76, options: [])
        g.setLineWidth(1)
        g.setStrokeColor(ink(0xffffff, 0.57))
        g.strokeEllipse(in: rect.insetBy(dx: 1, dy: 1))
        g.setStrokeColor(ink(0xffffff, 0.32))
        g.addArc(center: p, radius: r - 4, startAngle: 3.2, endAngle: 4.9, clockwise: false)
        g.strokePath()
    }

    func write(_ directory: URL) throws {
        let stock = NSImage(contentsOfFile: "/System/Library/Desktop Pictures/Mac Blue.heic")
        let art = [
            ("Eclipse", DialRenderer()), ("Intaglio", DialRenderer(paper: etching)),
            ("Lens", DialRenderer(paper: lens)),
        ]
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = CGRect(x: 530, y: 260, width: 380, height: 380)
        for (name, painter) in art {
            let image = Raster.image(size: screen.size, scale: 1) { g in
                g.setFillColor(ink(0x405862))
                g.fill(screen)
                stock?.draw(
                    in: screen, from: .zero, operation: .sourceOver, fraction: 0.9,
                    respectFlipped: true, hints: nil)
                g.translateBy(x: frame.minX, y: frame.minY)
                painter.draw(in: g, items: items, layout: layout, selected: 2, edition: edition)
            }
            try Raster.png(image).write(to: directory.appendingPathComponent("\(name).png"))
        }
        let matrix = Raster.image(size: CGSize(width: 1320, height: 920), scale: 1) { g in
            for (col, pair) in art.enumerated() {
                for row in 0..<2 {
                    g.saveGState()
                    g.translateBy(x: CGFloat(col * 440), y: CGFloat(row * 460))
                    let tile = CGRect(x: 0, y: 0, width: 440, height: 460)
                    g.setFillColor(row == 0 ? ink(0xeceae4) : ink(0x282828))
                    g.fill(tile)
                    g.saveGState()
                    g.translateBy(x: 30, y: 25)
                    pair.1.draw(
                        in: g, items: items, layout: layout, selected: 2,
                        edition: edition, solid: true)
                    g.restoreGState()
                    let attr: [NSAttributedString.Key: Any] = [
                        .font: NSFont.systemFont(ofSize: 15, weight: .medium),
                        .foregroundColor: row == 0 ? NSColor.black : NSColor.white,
                    ]
                    let text = pair.0 as NSString
                    text.draw(
                        at: .init(x: 220 - text.size(withAttributes: attr).width / 2, y: 421),
                        withAttributes: attr)
                    if row == 1 {
                        g.setBlendMode(.saturation)
                        g.setFillColor(ink(0x808080))
                        g.fill(tile)
                    }
                    g.restoreGState()
                }
            }
        }
        try Raster.png(matrix).write(to: directory.appendingPathComponent("Comparison.png"))
        let dial = DialRenderer()
        let checks = Raster.image(size: CGSize(width: 1320, height: 880), scale: 1) { g in
            for i in 0..<6 {
                g.saveGState()
                g.translateBy(x: CGFloat(i % 3 * 440), y: CGFloat(i / 3 * 440))
                let tile = CGRect(x: 0, y: 0, width: 440, height: 440)
                g.clip(to: tile)
                g.setFillColor(ink(i % 3 == 0 ? 0xfcfcfa : 0x111419))
                g.fill(tile)
                if i % 3 == 2 {
                    stock?.draw(
                        in: tile, from: .zero, operation: .sourceOver,
                        fraction: 0.95, respectFlipped: true, hints: nil)
                    for j in 0..<24 {
                        let line =
                            "Type     Rev. \(j)         ◯     Contrast and text test    0123456789     "
                            as NSString
                        line.draw(
                            at: CGPoint(x: 0, y: 19 * j),
                            withAttributes: [
                                .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                                .foregroundColor: NSColor.white,
                            ])
                    }
                }
                g.translateBy(x: 30, y: 30)
                dial.draw(
                    in: g, items: items, layout: layout, selected: 6, edition: edition,
                    highContrast: i >= 3)
                g.restoreGState()
            }
        }
        try Raster.png(checks).write(to: directory.appendingPathComponent("Backgrounds.png"))
    }
}
