import AppKit
import OrbitCore
import OrbitKit

extension Studio {
    /// Alternate two apps to compare the same slot on successive visits.
    /// Deterministic entropy is confined to Studio. The app seeds each dial independently.
    static func paperProofs(_ items: [OrbitItem], to root: URL) throws {
        let layout = OrbitLayout(count: 12, shortEdge: 900)
        let size = CGSize(width: layout.diameter, height: layout.diameter)
        let edition = Edition(day: 20261218, minute: 1120)
        var paper = PaperMotion(seed: Variation("zOrbit paper proof"))
        for index in 0..<12 {
            let selected = index.isMultiple(of: 2) ? 2 : 3
            let now = Double(index)
            paper.advance(at: now, animated: false)
            let painter = DialRenderer.eclipse(paper.shape(at: now))
            let image = Raster.image(size: size) { g in
                painter.draw(
                    in: g, items: items, layout: layout, selected: selected,
                    edition: edition, solid: true)
            }
            try Raster.png(image).write(to: root.appendingPathComponent("Fold-\(index).png"))
        }

        let side = 2 * layout.core
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let start = ProcessInfo.processInfo.systemUptime
        for i in 0..<120 {
            autoreleasepool {
                let t = Double(i) / 60
                if i.isMultiple(of: 20) { paper.advance(at: t, animated: true) }
                _ = Raster.image(size: bounds.size) { g in
                    CutPaper.layers(g, in: bounds, shape: paper.shape(at: t), angle: .pi / 3)
                }
            }
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        let ms = String(format: "%.2f", elapsed * 1000 / 120)
        print("120 offscreen @2x center renders, \(ms) ms average")
    }
}
