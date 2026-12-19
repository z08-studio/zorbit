import AppKit
import OrbitCore
import OrbitKit

/// A controlled Notes-to-Safari example. The renderer and session ordering are
/// the same as the shipping app. No foreground windows are opened or read.
@MainActor
enum OrderStudy {
    static func write(_ items: [OrbitItem], to root: URL, exportSteps: Bool) throws {
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        var history = AppHistory()
        history.reconcile(items.map(\.id))
        for slot in [4, 2, 4, 2, 3, 8, 4] {
            history.activated(items[slot].id)
        }
        let painter = DialRenderer()
        let edition = Edition(day: 20261218, minute: 1120)
        var examples = [String: [String]]()
        for mode in SwitchOrder.allCases {
            guard
                var session = SwitchSession(
                    history: history, current: items[4].id, shortEdge: 900, now: 0, order: mode),
                let arranged = session.entries(from: byID)
            else { throw CocoaError(.fileReadCorruptFile) }
            let size = CGSize(width: session.layout.diameter, height: session.layout.diameter)
            let key = mode.rawValue
            var sequence = [String]()
            for step in 1...items.count {
                let name = arranged[session.selected].name
                sequence.append(name)
                func frame(_ scale: CGFloat) -> NSImage {
                    Raster.image(size: size, scale: scale) { g in
                        painter.draw(
                            in: g, items: arranged, layout: session.layout, selected: session.selected,
                            edition: edition, scale: scale, solid: true)
                    }
                }
                if session.key == items[2].id {
                    try Raster.png(frame(2)).write(to: root.appendingPathComponent("Order-\(key).png"))
                    print("\(key): \(step) presses to \(name)")
                }
                if exportSteps {
                    let image = frame(0.86)
                    guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                        let jpeg = NSBitmapImageRep(cgImage: cg).representation(
                            using: .jpeg, properties: [.compressionFactor: 0.64])
                    else { throw CocoaError(.fileWriteUnknown) }
                    try jpeg.write(to: root.appendingPathComponent("\(key)-\(step).jpg"))
                }
                session.step(1)
            }
            examples[key] = sequence
        }
        if exportSteps {
            try JSONEncoder().encode(examples).write(to: root.appendingPathComponent("paths.json"))
        }
    }
}
