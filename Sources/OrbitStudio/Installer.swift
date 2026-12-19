import AppKit
import OrbitKit

/// Finder supplies the two real icons and their localized names.
@MainActor
func drawInstaller(in folder: URL) throws {
    for factor in [1, 2] {
        let image = Raster.image(size: .init(width: 628, height: 390), scale: CGFloat(factor)) { g in
            let page = CGRect(x: 0, y: 0, width: 628, height: 390)
            func ink(_ hex: Int, _ a: Double = 1) -> NSColor {
                NSColor(
                    srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
                    blue: Double(hex & 255) / 255, alpha: a)
            }
            let inkBlack = ink(0x122234)
            NSGradient(colors: [ink(0xf6f3ed), ink(0xf8f2e8), ink(0xe9c7a9)])?.draw(in: page, angle: 90)
            func text(_ line: String, y: CGFloat, font: NSFont, color: NSColor) {
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let width = (line as NSString).size(withAttributes: attributes).width
                (line as NSString).draw(
                    at: CGPoint(x: page.midX - width / 2, y: y), withAttributes: attributes)
            }
            text("zOrbit", y: 34, font: .systemFont(ofSize: 29, weight: .semibold), color: inkBlack)
            text(
                "Drag zOrbit to Applications", y: 75, font: .systemFont(ofSize: 14, weight: .medium),
                color: ink(0x49505a))
            g.setLineWidth(1.8)
            g.setLineCap(.round)
            g.setLineJoin(.round)
            g.setStrokeColor(ink(0x384456).cgColor)
            g.move(to: .init(x: 258, y: 181))
            g.addQuadCurve(to: .init(x: 368, y: 181), control: .init(x: 314, y: 136))
            g.strokePath()
            g.move(to: .init(x: 355, y: 182))
            g.addLine(to: .init(x: 369, y: 181))
            g.addLine(to: .init(x: 365, y: 168))
            g.strokePath()
            g.setFillColor(ink(0xe26a42).cgColor)
            g.fillEllipse(in: .init(x: 253, y: 176, width: 10, height: 10))
            // The first edition's coastline, kept below the Finder labels.
            g.setFillColor(ink(0xe8613c).cgColor)
            g.fillEllipse(in: CGRect(x: 264, y: 284, width: 100, height: 100))
            func ridge(_ y0: CGFloat, _ a: CGPoint, _ b: CGPoint, _ end: CGFloat, _ hex: Int) {
                g.move(to: CGPoint(x: 0, y: y0))
                g.addCurve(to: .init(x: page.maxX, y: end), control1: a, control2: b)
                g.addLine(to: .init(x: page.maxX, y: page.maxY))
                g.addLine(to: .init(x: 0, y: page.maxY))
                g.closePath()
                g.setFillColor(ink(hex).cgColor)
                g.fillPath()
            }
            ridge(353, .init(x: 350, y: 411), .init(x: 415, y: 240), 295, 0x374f63)
            ridge(285, .init(x: 271, y: 263), .init(x: 235, y: 375), 365, 0x22374c)
            ridge(371, .init(x: 312, y: 276), .init(x: 305, y: 414), 314, 0x112130)
            text(
                "z08 studio", y: 356, font: .systemFont(ofSize: 12, weight: .medium),
                color: ink(0xfff6ea, 0.9))
        }
        let file = factor == 1 ? "Horizon.png" : "Horizon@2x.png"
        try Raster.png(image).write(to: folder.appendingPathComponent(file))
    }
}
