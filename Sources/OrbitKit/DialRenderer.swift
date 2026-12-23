import AppKit
import OrbitCore

@MainActor
public final class DialRenderer {
    private let artwork = Artwork()
    private let milk = Ink(0xfff6df)
    private let black = Ink(0x040915)

    // Design studies can substitute a print. Selection, label and icon geometry
    // stay identical so a comparison is about the artwork, not hit targets.
    public typealias Paper = @MainActor (CGContext, CGRect, CGFloat) -> Void
    private let paper: Paper?
    public init(paper: Paper? = nil) { self.paper = paper }

    /// Offscreen equivalent of the live paper layer, for reproducible proofs.
    package static func eclipse(_ shape: PaperShape) -> DialRenderer {
        DialRenderer { g, rect, angle in CutPaper.draw(g, in: rect, shape: shape, angle: angle) }
    }

    public func draw(
        in g: CGContext, items: [OrbitItem], layout: OrbitLayout, selected: Int,
        edition: Edition, scale: CGFloat = 2, highContrast: Bool = false,
        solid: Bool = false, includeLight: Bool = true, windows: WindowPicker? = nil
    ) {
        guard items.count == layout.count, items.indices.contains(selected) else { return }
        let item = items[selected]
        let center = layout.center
        let radius = layout.radius
        let r = layout.core
        let page = layout.page(of: selected)
        let coreAngle = layout.angle(of: selected)
        let palette = edition.light
        let foil = palette.foil.mix(item.color, 0.13)
        let highlight = highContrast ? Ink(0xffffff) : milk.mix(item.color, 0.135)
        let width = highContrast ? 1.6 : 0.8

        rim(
            g, item: item, layout: layout, selected: selected, palette: palette, foil: foil,
            solid: solid, highContrast: highContrast)

        g.isolated {
            g.setShadow(offset: .zero, blur: 9, color: black.cg(0.7))
            g.fillCircle(center, r, black.cg())
        }
        if let paper {
            g.isolated {
                g.clipCircle(center, r)
                paper(g, CGRect(center: center, radius: r), coreAngle)
                if windows?.selected == nil && (windows != nil || layout.pageCount > 1) {
                    // A count or page indicator moves the title above the dark foreground.
                    let y = center.y + r * (windows == nil ? 0.49 : 0.25)
                    g.linear(
                        [black.cg(0), black.cg(highContrast ? 0.87 : 0.60), black.cg(0.18)],
                        from: CGPoint(x: center.x, y: y - r * 0.42),
                        to: CGPoint(x: center.x, y: y + r * 0.5), at: [0, 0.45, 1])
                }
            }
        } else {
            let art = artwork.printLayer(edition, diameter: r * 2, scale: scale)
            art.draw(
                in: CGRect(center: center, radius: r), from: .zero, operation: .sourceOver,
                fraction: 1, respectFlipped: true, hints: nil)
            if !highContrast { artwork.printMark(g, item: item, center: center, radius: r, angle: coreAngle) }
        }
        g.setLineWidth(width)
        g.setStrokeColor(foil.cg(highContrast ? 0.85 : 0.46))
        g.strokeEllipse(in: CGRect(center: center, radius: r))
        if includeLight {
            paintLight(
                g, layout: layout, selected: selected, angle: coreAngle, color: item.color,
                highContrast: highContrast)
        }

        paintOrbit(
            g, items: items, layout: layout, selected: selected, highlight: highlight,
            highContrast: highContrast)

        if let windows, windows.selected != nil {
            paintWindows(
                g, picker: windows, layout: layout, app: item.name,
                highlight: highlight, highContrast: highContrast)
            return
        }
        let multi = layout.pageCount > 1
        let fontSize = min(20, max(15, r * 0.16)) * min(1, r / 66)
        let titleY = center.y + r * (windows != nil ? (multi ? 0.25 : 0.31) : (multi ? 0.49 : 0.61))
        title(
            item.name, in: g, center: CGPoint(x: radius, y: titleY),
            width: r * (windows != nil ? 1.58 : (multi ? 1.47 : 1.30)), size: fontSize,
            highContrast: highContrast)
        if let windows {
            paintWindowCount(g, picker: windows, layout: layout, highContrast: highContrast)
        }
        if multi {
            title(
                "\(page + 1) / \(layout.pageCount)", in: g,
                center: CGPoint(x: radius, y: center.y + r * 0.73),
                width: r * 0.98, size: min(12, r * 0.15), highContrast: highContrast, small: true)
        }
    }

    package func paintLight(
        _ g: CGContext, layout: OrbitLayout, selected: Int, angle: CGFloat, color: Ink,
        highContrast: Bool
    ) {
        let count = layout.pages[layout.page(of: selected)].count
        let radius = layout.core
        let highlight = highContrast ? Ink(0xffffff) : milk.mix(color, 0.135)
        g.isolated {
            if !highContrast { g.setShadow(offset: .zero, blur: 6, color: highlight.cg(0.66)) }
            let half = min(0.52, 2.9 / CGFloat(count) + 0.055)
            g.crescent(
                at: layout.center, angle: angle, radius: radius + 0.9, halfAngle: half,
                depth: highContrast ? 7 : min(6.5, radius * 0.061), color: highlight.cg())
        }
    }

    private func rim(
        _ g: CGContext, item: OrbitItem, layout: OrbitLayout, selected: Int,
        palette: Light, foil: Ink, solid: Bool, highContrast: Bool
    ) {
        let center = layout.center, radius = layout.radius
        let width: CGFloat = highContrast ? 1.6 : 0.8
        // Smoked glass over a live, circular visual effect. No screen pixels are read.
        g.saveGState()
        defer { g.restoreGState() }
        let opacity: CGFloat = solid || highContrast ? 1.0 : 0.89
        let top = palette.zenith.mix(Ink(0x303239), 0.72)
        let bottom = palette.near.mix(Ink(0x17191f), 0.85)
        let fill = [top.cg(opacity), black.mix(Ink(0x20232e), 0.48).cg(opacity), bottom.cg(opacity)]
        let halo = [item.color.cg(highContrast ? 0.08 : 0.25), item.color.cg(0.0)]
        let outline = highContrast ? NSColor.white.cgColor : foil.cg(0.57)
        g.clipCircle(center, radius)
        g.linear(
            fill, from: CGPoint(x: radius * 0.4, y: 0),
            to: CGPoint(x: radius * 1.6, y: 2 * radius))
        g.radial(halo, center: layout.position(of: selected), radius: layout.rimWidth * 1.16)
        g.setLineWidth(width * 2)
        g.setStrokeColor(outline)
        g.strokeEllipse(in: CGRect(center: center, radius: radius))
    }

    private func paintOrbit(
        _ g: CGContext, items: [OrbitItem], layout: OrbitLayout,
        selected: Int, highlight: Ink, highContrast: Bool
    ) {
        let slots = layout.pages[layout.page(of: selected)]
        let center = layout.center, angle = layout.angle(of: selected), r = layout.core
        let target = layout.position(of: selected)
        let haloRadius = min(layout.rimWidth * 0.354, layout.iconSize * 0.54)
        g.isolated {
            let rect = CGRect(center: target, radius: haloRadius)
            let halo = CGPath(
                roundedRect: rect, cornerWidth: haloRadius * 0.78,
                cornerHeight: haloRadius * 0.78, transform: nil)
            g.addPath(halo)
            g.setFillColor(highlight.cg(highContrast ? 0.94 : 0.245))
            g.fillPath()
            g.addPath(halo)
            g.setLineWidth(highContrast ? 2.4 : 1.05)
            g.setStrokeColor(highlight.cg(highContrast ? 1 : 0.80))
            g.strokePath()
            g.setLineCap(.round)
            let half = min(0.17, 1.8 / CGFloat(slots.count))
            g.setLineWidth(highContrast ? 4.0 : 2.5)
            g.setStrokeColor(highlight.cg())
            g.addArc(
                center: center, radius: r + (layout.rimWidth * 0.064),
                startAngle: angle - .pi / 2 - half,
                endAngle: angle - .pi / 2 + half, clockwise: false)
            g.strokePath()
        }

        for index in slots {
            let icon = items[index].icon
            let iconRadius = layout.iconSize * (index == selected ? 0.535 : 0.48)
            let iconFrame = CGRect(center: layout.position(of: index), radius: iconRadius)
            g.isolated {
                g.setShadow(offset: CGSize(width: 0, height: -1), blur: 3, color: black.cg(0.42))
                icon.draw(
                    in: iconFrame, from: .zero, operation: .sourceOver,
                    fraction: 1, respectFlipped: true,
                    hints: [.interpolation: NSImageInterpolation.high])
            }
        }

    }

    func title(
        _ text: String, in context: CGContext, center: CGPoint, width: CGFloat,
        size: CGFloat, highContrast: Bool, small: Bool = false
    ) {
        let content = text.replacingOccurrences(of: "\n", with: " ") as NSString
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingMiddle
        var font =
            small
            ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
            : NSFont.systemFont(ofSize: size, weight: .semibold)
        let length = content.size(withAttributes: [.font: font]).width
        if !small && length > width {
            font = NSFont.systemFont(
                ofSize: min(size, max(12, floor(size * width / length))), weight: .semibold)
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .paragraphStyle: paragraph,
            .foregroundColor: NSColor.white.withAlphaComponent(small && !highContrast ? 0.82 : 1),
        ]
        let line = ceil(font.ascender - font.descender + font.leading + 2)
        let rect = CGRect(x: center.x - width / 2, y: center.y - line / 2, width: width, height: line)
        context.isolated {
            context.setShadow(offset: CGSize(width: 0, height: -1), blur: 4, color: black.cg(0.96))
            content.draw(
                with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                attributes: attributes)
        }
    }

    public func cover(edition: Edition, centerArt: CenterArt = .daylight) -> NSImage {
        Raster.image(size: .init(width: 226, height: 226)) { g in
            let center = CGPoint(x: 113, y: 113)
            let rim: CGFloat = 94
            let angle: CGFloat = .pi / 3
            let color = edition.light.foil.mix(milk, 0.44)
            g.setLineWidth(1.2)
            g.setStrokeColor(color.cg(0.85))
            g.addArc(
                center: center, radius: rim, startAngle: -.pi / 6 + 0.18,
                endAngle: -.pi / 6 + .pi * 2 - 0.18, clockwise: false)
            g.strokePath()
            g.setShadow(offset: .zero, blur: 6, color: black.cg(0.4))
            let rect = CGRect(center: center, radius: 74)
            switch centerArt {
            case .paper:
                CutPaper.draw(g, in: rect, shape: .opening, angle: angle)
            case .daylight:
                artwork.printLayer(edition, diameter: 148, scale: 2).draw(
                    in: rect, from: .zero, operation: .sourceOver,
                    fraction: 1, respectFlipped: true, hints: nil)
            }
            g.crescent(at: center, angle: angle, radius: 75, halfAngle: 0.67, depth: 5, color: milk.cg())
            g.fillCircle(CGPoint(x: 113 + rim * sin(angle), y: 113 - rim * cos(angle)), 7, milk.cg())
        }
    }

    public func appIcon(size: CGFloat) -> NSImage {
        Raster.image(size: CGSize(width: size, height: size), scale: 1) { g in
            g.scaleBy(x: size / 1024, y: size / 1024)
            let field = CGRect(x: 100, y: 100, width: 824, height: 824)
            let shape = CGPath(roundedRect: field, cornerWidth: 188, cornerHeight: 188, transform: nil)
            g.isolated {
                g.setShadow(offset: .init(width: 0, height: -15), blur: 28, color: black.cg(0.36))
                g.setFillColor(black.cg())
                g.addPath(shape)
                g.fillPath()
            }
            g.addPath(shape)
            g.clip()
            g.linear(
                [Ink(0x293446).cg(), Ink(0x070f1f).cg()],
                from: CGPoint(x: 180, y: 120), to: CGPoint(x: 680, y: 920))
            let center = CGPoint(x: 512, y: 512)
            let art = artwork.printLayer(Edition(day: 20261218, minute: 1120), diameter: 518, scale: 1)
            art.draw(
                in: .init(center: center, radius: 259), from: .zero,
                operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            let angle = CGFloat.pi / 3
            g.crescent(at: center, angle: angle, radius: 265, halfAngle: 0.97, depth: 36, color: milk.cg())
            g.setStrokeColor(Ink(0xf6c896).cg())
            g.setLineWidth(size < 48 ? 30 : 17)
            g.setLineCap(.round)
            g.addArc(
                center: center, radius: 327, startAngle: -.pi / 6 + 0.31,
                endAngle: -.pi / 6 + .pi * 2 - 0.31, clockwise: false)
            g.strokePath()
            g.fillCircle(
                .init(x: 512 + 327 * sin(angle), y: 512 - 327 * cos(angle)),
                size < 48 ? 71 : 54, milk.cg())
        }
    }
}
