import AppKit
import OrbitCore

/// Drawing and hit testing use the same dimensions, in flipped dial coordinates.
struct SessionDial {
    let layout: OrbitLayout
    let picker: SessionPicker
    var scale: CGFloat { min(1, layout.core / 75) }
    var center: CGPoint { layout.center }
    var countButton: CGRect {
        let r = layout.core
        let width = min(94, r * 1.04)
        let y = center.y + r * (layout.pageCount > 1 ? 0.50 : 0.62)
        return CGRect(x: center.x - width / 2, y: y - 12 * scale, width: width, height: 24 * scale)
    }
    var rowHeight: CGFloat { min(30, max(23 * scale, layout.core * 0.245)) }
    var rows: Range<Int> {
        picker.visibleRows(capacity: min(6, max(2, Int(layout.core * 1.01 / rowHeight))))
    }

    func row(_ index: Int) -> CGRect {
        let width = layout.core * 1.61
        let offset = CGFloat(index - rows.lowerBound) - CGFloat(rows.count) * 0.5
        return CGRect(
            x: center.x - width / 2, y: center.y + offset * rowHeight,
            width: width, height: rowHeight)
    }

    func contains(_ point: CGPoint) -> Bool {
        hypot(point.x - center.x, point.y - center.y) <= layout.core
    }

    func row(at point: CGPoint) -> Int? {
        rows.first { row($0).contains(point) }
    }
}

extension SessionPicker {
    func label(at index: Int) -> String {
        let title = rows[index].title
        return title.isEmpty ? localized("Session \(index + 1)", "会话 \(index + 1)") : title
    }

    var announcement: String {
        guard let selected else {
            let sessions = count == 1 ? "1 session" : "\(count) sessions"
            return localized("\(sessions). Use up or down to choose.", "\(count) 个会话，按上下键选择。")
        }
        let state = rows[selected].isWorking ? localized(", working", "，运行中") : localized(", session", "，会话")
        let number = localized("\(selected + 1) of \(count)", "第 \(selected + 1) 个，共 \(count) 个")
        return "\(label(at: selected))\(state), \(number)"
    }
}

extension DialRenderer {
    func paintSessionCount(_ g: CGContext, picker: SessionPicker, layout: OrbitLayout, highContrast: Bool) {
        let dial = SessionDial(layout: layout, picker: picker)
        let rect = dial.countButton
        let radius = rect.height / 2
        let pill = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        g.isolated {
            g.addPath(pill)
            g.setFillColor(Ink(0x071425).cg(highContrast ? 1 : 0.72))
            g.fillPath()
            g.addPath(pill)
            g.setLineWidth(highContrast ? 1.5 : 0.8)
            g.setStrokeColor(NSColor.white.withAlphaComponent(highContrast ? 1 : 0.48).cgColor)
            g.strokePath()
        }
        let size = 12 * dial.scale
        drawSymbol(
            "bubble.left.and.bubble.right", at: CGPoint(x: rect.minX + rect.width * 0.22, y: rect.midY),
            size: size, color: .white)
        title(
            "\(picker.count)", in: g, center: CGPoint(x: rect.midX - rect.width * 0.04, y: rect.midY),
            width: rect.width * 0.29, size: size, highContrast: true, small: true)
        title(
            "↑↓", in: g, center: CGPoint(x: rect.maxX - rect.width * 0.22, y: rect.midY),
            width: rect.width * 0.33, size: size, highContrast: highContrast, small: true)
    }

    func paintSessions(
        _ g: CGContext, picker: SessionPicker, layout: OrbitLayout, app: String, highlight: Ink,
        highContrast: Bool
    ) {
        guard let selected = picker.selected else { return }
        let dial = SessionDial(layout: layout, picker: picker)
        let r = layout.core, center = layout.center
        let size = min(15, max(12, r * 0.125)) * dial.scale
        let dark = NSColor(srgbRed: 0.025, green: 0.06, blue: 0.11, alpha: 1)
        let light = NSColor(cgColor: highlight.cg()) ?? .white
        g.isolated {
            g.clipCircle(center, r - 0.5)
            g.fillCircle(center, r, Ink(0x061020).cg(highContrast ? 1 : 0.80))
            title(
                app, in: g, center: CGPoint(x: center.x, y: center.y - r * 0.67),
                width: r * 1.18, size: size + 1, highContrast: highContrast)
            for index in dial.rows {
                let rect = dial.row(index)
                let active = index == selected
                let text: NSColor = active ? dark : .white
                if active {
                    let path = CGPath(
                        roundedRect: rect.insetBy(dx: 0, dy: 0.7), cornerWidth: 7, cornerHeight: 7,
                        transform: nil)
                    g.addPath(path)
                    g.setFillColor(light.cgColor)
                    g.fillPath()
                }
                let padding: CGFloat = 8 * dial.scale
                let icon = CGRect(
                    x: rect.minX + padding, y: rect.minY, width: size * 1.4, height: rect.height)
                let titleX = icon.maxX + 3 * dial.scale
                let titleRect = CGRect(
                    x: titleX, y: rect.minY, width: rect.maxX - padding - titleX, height: rect.height)
                let working = picker.rows[index].isWorking
                let accent = active ? Ink(0x106750) : Ink(0x75E5BF)
                let color = working && !highContrast ? NSColor(cgColor: accent.cg()) ?? text : text
                drawSymbol(
                    working ? "waveform" : "bubble.left", at: CGPoint(x: icon.midX, y: icon.midY),
                    size: size * 0.92, color: color)
                let font = NSFont.systemFont(ofSize: size, weight: active ? .semibold : .regular)
                drawLine(picker.label(at: index), in: titleRect, font: font, color: text)
            }
            let position = "\(selected + 1) / \(picker.count)"
            let footer =
                picker.rows[selected].isWorking
                ? localized("Working", "运行中") + "  ·  " + position : position
            title(
                footer, in: g, center: CGPoint(x: center.x, y: center.y + r * 0.69),
                width: r * 1.12, size: min(12, size * 0.91), highContrast: highContrast, small: true)
        }
    }

    private func drawLine(_ text: String, in rect: CGRect, font: NSFont, color: NSColor) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingMiddle
        let height = ceil(font.ascender - font.descender + font.leading + 2)
        let line = CGRect(x: rect.minX, y: rect.midY - height / 2, width: rect.width, height: height)
        (text as NSString).draw(
            with: line, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }

    private func drawSymbol(_ name: String, at point: CGPoint, size: CGFloat, color: NSColor) {
        let style = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
            .applying(.init(paletteColors: [color]))
        guard
            let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(style)
        else { return }
        let rect = CGRect(
            x: point.x - symbol.size.width / 2, y: point.y - symbol.size.height / 2,
            width: symbol.size.width, height: symbol.size.height)
        symbol.draw(
            in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
