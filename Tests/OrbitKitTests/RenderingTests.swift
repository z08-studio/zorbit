import AppKit
import OrbitCore
import OrbitKit
import Testing

@MainActor
private func proof(
    _ painter: DialRenderer, choice: Int, minute: Int = 1120, day: Int = 20261218,
    high: Bool = false, count: Int = 12, title: String = "App"
) throws -> Data {
    _ = NSApplication.shared
    let icon = NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app")
    let entries = (0..<count).map { OrbitItem(id: "app.\($0)", name: "\(title) \($0)", icon: icon) }
    let layout = OrbitLayout(count: count, shortEdge: 780)
    let image = Raster.image(size: .init(width: layout.diameter, height: layout.diameter), scale: 1) { g in
        painter.draw(
            in: g, items: entries, layout: layout, selected: choice,
            edition: Edition(day: day, minute: minute), scale: 1, highContrast: high, solid: true)
    }
    return try Raster.png(image)
}

@Test("A to B to A reproduces the plate and selection exactly")
@MainActor
func sameMoment() throws {
    let dial = DialRenderer()
    let a = try proof(dial, choice: 2)
    let b = try proof(dial, choice: 3)
    let c = try proof(dial, choice: 2)
    #expect(a == c)
    #expect(a != b)
    let other = try proof(DialRenderer(), choice: 2)
    #expect(a == other)
}

@Test("Time, date, high contrast and cursor position have independent consequences")
@MainActor
func variations() throws {
    let dial = DialRenderer()
    let a = try proof(dial, choice: 6)
    let b = try proof(dial, choice: 6, minute: 0)
    let c = try proof(dial, choice: 6, day: 20261219)
    let d = try proof(dial, choice: 6, high: true)
    #expect(Set([a, b, c, d]).count == 4)
    let crowded = try proof(
        dial, choice: 29, high: true, count: 30, title: "安静书写 A very long name for an app")
    #expect(crowded.count > 5_000)
}

@Test("The panel has no rectangular fill outside its circular edge")
@MainActor
func transparentCorners() throws {
    let bitmap = try #require(NSBitmapImageRep(data: try proof(DialRenderer(), choice: 2)))
    #expect(bitmap.pixelsWide == 380)
    #expect(bitmap.pixelsHigh == 380)
    #expect(bitmap.colorAt(x: 0, y: 0)?.alphaComponent == 0)
    #expect(bitmap.colorAt(x: 190, y: 190)?.alphaComponent == 1)
}

@Test("The animation layer contains only the directional light")
@MainActor
func focusDirection() throws {
    _ = NSApplication.shared
    let dial = DialRenderer()
    let layout = OrbitLayout(count: 12, shortEdge: 900)
    let angle: CGFloat = .pi / 2
    let canvas = Raster.image(size: CGSize(width: 380, height: 380), scale: 1) { g in
        dial.paintLight(
            g, layout: layout, selected: 3, angle: angle,
            color: Ink(0xffffff), highContrast: true)
    }
    let data = try Raster.png(canvas)
    let image = try #require(NSBitmapImageRep(data: data))
    let x = Int(layout.radius + layout.core - 3)
    let atEast = try #require(image.colorAt(x: x, y: 190))
    #expect(atEast.alphaComponent > 0.95)
    #expect(image.colorAt(x: 190, y: 190)?.alphaComponent == 0)
    #expect(image.colorAt(x: 380 - x, y: 190)?.alphaComponent == 0)
}
