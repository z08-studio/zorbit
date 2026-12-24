import AppKit
import OrbitCore
import OrbitKit
import Testing

func samplePicker() -> SessionPicker? {
    SessionPicker([
        .init(title: "One", isWorking: true),
        .init(title: "中文标题", isWorking: false),
        .init(title: "Three", isWorking: false),
    ])
}

@MainActor
private func proof(
    _ painter: DialRenderer, choice: Int, minute: Int = 1120, day: Int = 20261218,
    high: Bool = false, count: Int = 12, title: String = "App", sessions: SessionPicker? = nil
) throws -> Data {
    _ = NSApplication.shared
    let icon = NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app")
    let entries = (0..<count).map { OrbitItem(id: "app.\($0)", name: "\(title) \($0)", icon: icon) }
    let layout = OrbitLayout(count: count, shortEdge: 780)
    let image = Raster.image(size: .init(width: layout.diameter, height: layout.diameter), scale: 1) { g in
        painter.draw(
            in: g, items: entries, layout: layout, selected: choice,
            edition: Edition(day: day, minute: minute), scale: 1, highContrast: high, solid: true,
            sessions: sessions)
    }
    return try Raster.png(image)
}

@Test("The count and an open session list repaint only the center of the dial")
@MainActor
func sessionRendering() throws {
    let dial = DialRenderer()
    let base = try proof(dial, choice: 6)
    var picker = try #require(samplePicker())
    let count = try proof(dial, choice: 6, sessions: picker)
    let renamed = try #require(
        SessionPicker(Array(repeating: .init(title: "Other", isWorking: false), count: 3)))
    #expect(try proof(dial, choice: 6, sessions: renamed) == count)
    picker.step(1)
    let opened = try proof(dial, choice: 6, sessions: picker)
    picker.step(1)
    let other = try proof(dial, choice: 6, sessions: picker)
    #expect(Set([base, count, opened, other]).count == 4)
    #expect(try proof(dial, choice: 6) == base)
    let plain = try #require(NSBitmapImageRep(data: base))
    for data in [count, opened, other] {
        let image = try #require(NSBitmapImageRep(data: data))
        for index in 0..<12 {
            let point = OrbitLayout(count: 12, shortEdge: 780).position(of: index)
            let x = Int(point.x), y = Int(point.y)
            #expect(plain.colorAt(x: x, y: y) == image.colorAt(x: x, y: y))
        }
    }
}

@Test("Paper Eclipse changes inside the aperture when returning to an app")
@MainActor
func paperRendering() throws {
    var paper = PaperMotion(seed: Variation("paper rendering"))
    paper.advance(at: 0, animated: false)
    let first = try proof(.eclipse(paper.shape(at: 0)), choice: 2)
    paper.advance(at: 1, animated: true)
    paper.advance(at: 2, animated: true)
    let last = try proof(.eclipse(paper.shape(at: 3)), choice: 2)
    #expect(first != last)
    let a = try #require(NSBitmapImageRep(data: first))
    let b = try #require(NSBitmapImageRep(data: last))
    let layout = OrbitLayout(count: 12, shortEdge: 780)
    for index in 0..<12 {
        let point = layout.position(of: index)
        let x = Int(point.x), y = Int(point.y)
        #expect(a.colorAt(x: x, y: y) == b.colorAt(x: x, y: y))
    }
    #expect(b.colorAt(x: 0, y: 0)?.alphaComponent == 0)
    #expect(b.colorAt(x: 190, y: 190)?.alphaComponent == 1)
}

@Test("Daily Landscape reproduces the plate and selection exactly on return")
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

@Test("Ink Mountains keeps the landscape fixed as focus, date and time change")
@MainActor
func inkRendering() throws {
    let dial = DialRenderer(centerArt: .ink)
    let a = try proof(dial, choice: 2)
    let b = try proof(dial, choice: 3)
    #expect(a != b)
    #expect(try proof(dial, choice: 2, minute: 0, day: 20261224) == a)
    let first = try #require(NSBitmapImageRep(data: a))
    let next = try #require(NSBitmapImageRep(data: b))
    #expect(first.colorAt(x: 0, y: 0)?.alphaComponent == 0)
    for x in stride(from: 140, through: 240, by: 20) {
        for y in stride(from: 135, through: 225, by: 15) {
            #expect(first.colorAt(x: x, y: y)?.alphaComponent == 1)
            #expect(first.colorAt(x: x, y: y) == next.colorAt(x: x, y: y))
        }
    }
    #expect(try proof(dial, choice: 2, high: true) != a)
    var picker = try #require(samplePicker())
    let count = try proof(dial, choice: 29, count: 30, title: "演示文稿与产品设计草案", sessions: picker)
    picker.step(1)
    let list = try proof(dial, choice: 29, count: 30, title: "演示文稿与产品设计草案", sessions: picker)
    #expect(count != list)
    // A cached plate must not keep the last size, contrast, or session overlay.
    #expect(try proof(dial, choice: 2) == a)
}
