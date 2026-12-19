import AppKit
let label = CommandLine.arguments[1]
let number = Int(label.suffix(2))
let folder = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for point in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let pixels = point * scale
        let size = CGFloat(pixels)
        let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        let rect = CGRect(x: size * 0.1, y: size * 0.1, width: 0.8 * size, height: 0.8 * size)
        let shape = NSBezierPath(roundedRect: rect, xRadius: size * 0.18, yRadius: size * 0.18)
        if let number {
            NSColor(
                hue: (CGFloat(number) * 0.618).truncatingRemainder(dividingBy: 1),
                saturation: 0.63, brightness: 0.75, alpha: 1
            ).setFill()
        } else {
            let colors: [String: NSColor] = [
                "Dune": .systemOrange, "Pine": .systemGreen, "Ember": .systemRed,
            ]
            (colors[label] ?? .systemTeal).setFill()
        }
        shape.fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size * (number == nil ? 0.5 : 0.4), weight: .bold),
            .foregroundColor: NSColor.white,
        ]
        let text = (number == nil ? String(label.prefix(1)) : String(label.suffix(2))) as NSString
        let length = text.size(withAttributes: attrs)
        text.draw(
            at: .init(x: (size - length.width) / 2, y: (size - length.height) / 2), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        try image.representation(using: .png, properties: [:])!.write(
            to:
                folder.appendingPathComponent("icon_\(point)x\(point)\(suffix).png"))
    }
}
