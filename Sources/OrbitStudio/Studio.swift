import AppKit
import OrbitCore
import OrbitKit

@main
@MainActor
enum Studio {
    static func main() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.first == "replay" {
            OrderReplay.run()
            return
        }
        _ = NSApplication.shared
        let root = URL(fileURLWithPath: args.count > 1 ? args[1] : "Local/Proofs", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if args.first == "installer" {
            try drawInstaller(in: root)
            return
        }
        let painter = DialRenderer()
        if args.first == "icons" {
            for pt in [16, 32, 128, 256, 512] {
                for factor in 1...2 {
                    let file = "icon_\(pt)x\(pt)" + (factor == 2 ? "@2x" : "") + ".png"
                    let data = try Raster.png(painter.appIcon(size: CGFloat(pt * factor)))
                    try data.write(to: root.appendingPathComponent(file))
                }
            }
            return
        }
        let examples = catalog(systemOnly: args.contains("--system-only"))
        let minimum = ["studies", "ordering"].contains(args.first ?? "") ? 12 : 30
        guard examples.count >= minimum else {
            FileHandle.standardError.write(Data("OrbitStudio needs \(minimum) distinct sample apps.\n".utf8))
            throw CocoaError(.fileNoSuchFile)
        }
        if args.first == "ordering" {
            try OrderStudy.write(Array(examples.prefix(12)), to: root, exportSteps: args.contains("--steps"))
            return
        }
        if args.first == "studies" {
            try Studies(items: Array(examples.prefix(12))).write(root)
            return
        }
        if args.first == "interactive" {
            let demo = Preview(examples)
            withExtendedLifetime(demo) { NSApp.run() }
            return
        }
        let day = 20261218
        func render(
            _ name: String, count: Int = 12, selected: Int = 2, minute: Int = 1120,
            date: Int = 20261218, high: Bool = false, edge: CGFloat = 900,
            long: Bool = false
        ) throws {
            let layout = OrbitLayout(count: count, shortEdge: edge)
            var items = Array(examples.prefix(count))
            if long {
                let previous = items[selected]
                items[selected] = OrbitItem(
                    id: previous.id, name: "Visual Studio Code — Insiders", icon: previous.icon)
            }
            let size = CGSize(width: layout.diameter, height: layout.diameter)
            let edition = Edition(day: date, minute: minute)
            let image = Raster.image(size: size) { g in
                painter.draw(
                    in: g, items: items, layout: layout, selected: selected,
                    edition: edition, highContrast: high, solid: true)
            }
            try Raster.png(image).write(to: root.appendingPathComponent("\(name).png"))
        }
        try render("Dusk")
        try render("Next", selected: 3)
        try render("Morning", minute: 412)
        try render("Noon", minute: 752)
        try render("Midnight", minute: 1415)
        try render("Tomorrow", date: day + 1)
        try render("Eclipse", date: day + 2)
        try render("TideDawn", minute: 401, date: day + 1)
        try render("Three", count: 3)
        try render("Six", count: 6)
        try render("Eighteen", count: 18, selected: 9)
        try render("Thirty", count: 30, selected: 3)
        try render("Last", count: 30, selected: 29)
        try render("SmallDisplay", count: 30, selected: 22, edge: 560)
        try render("South", selected: 6)
        try render("Contrast", selected: 6, high: true)
        try render("LongName", selected: 6, long: true)
        try Raster.png(painter.appIcon(size: 512)).write(to: root.appendingPathComponent("Icon.png"))
        let all = Array(examples.prefix(12))
        let layout = OrbitLayout(count: 12, shortEdge: 900)
        let start = ProcessInfo.processInfo.systemUptime
        for i in 0..<120 {
            autoreleasepool {
                _ = Raster.image(size: CGSize(width: layout.diameter, height: layout.diameter)) { g in
                    painter.draw(
                        in: g, items: all, layout: layout, selected: i % 12,
                        edition: Edition(day: day, minute: 1120))
                }
            }
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        print(
            "120 offscreen @2x selection renders, \(String(format: "%.2f", elapsed * 1000 / 120)) ms average")
        let focusStart = ProcessInfo.processInfo.systemUptime
        for i in 0..<120 {
            autoreleasepool {
                _ = Raster.image(size: CGSize(width: layout.diameter, height: layout.diameter)) { g in
                    painter.paintLight(
                        g, layout: layout, selected: 3, angle: CGFloat(i) * .pi / 60,
                        color: all[3].color, highContrast: false)
                }
            }
        }
        let focusElapsed = ProcessInfo.processInfo.systemUptime - focusStart
        let ms = String(format: "%.2f", focusElapsed * 1000 / 120)
        print("120 offscreen @2x light-only renders, \(ms) ms average")
    }

    static func catalog(systemOnly: Bool) -> [OrbitItem] {
        let paths = [
            "/System/Library/CoreServices/Finder.app", "/System/Applications/Calendar.app",
            "/Applications/Safari.app", "/Applications/zTodo.app", "/System/Applications/Notes.app",
            "/System/Applications/Music.app", "/System/Applications/Maps.app",
            "/System/Applications/Mail.app",
            "/System/Applications/Messages.app", "/System/Applications/Photos.app", "/Applications/Xcode.app",
            "/Applications/Pages.app", "/System/Applications/Preview.app",
            "/System/Applications/FaceTime.app",
            "/System/Applications/Calculator.app", "/System/Applications/Contacts.app",
            "/System/Applications/Clock.app",
            "/System/Applications/Utilities/Terminal.app", "/System/Applications/Podcasts.app",
            "/Applications/zDraft.app", "/System/Applications/TV.app",
            "/System/Applications/System Settings.app",
            "/System/Applications/Shortcuts.app", "/System/Applications/Freeform.app",
            "/System/Applications/Utilities/Activity Monitor.app", "/System/Applications/Books.app",
            "/System/Applications/Dictionary.app", "/System/Applications/Stocks.app",
            "/System/Applications/Photo Booth.app", "/System/Applications/TextEdit.app",
            "/System/Applications/Reminders.app", "/System/Applications/Weather.app",
            "/System/Applications/Home.app", "/System/Applications/App Store.app",
            "/System/Applications/Font Book.app", "/System/Applications/Chess.app",
            "/System/Applications/Stickies.app", "/System/Applications/Image Capture.app",
            "/System/Applications/VoiceMemos.app", "/System/Applications/QuickTime Player.app",
            "/System/Applications/Utilities/Console.app",
        ]
        var seen = Set<String>()
        return paths.compactMap { path in
            if path.hasSuffix("/zTodo.app"), let icon = NSImage(contentsOfFile: "Design/References/zTodo.png")
            {
                // Keep the brief's reference app in the same slot on a clean Mac.
                return OrbitItem(id: "studio.z08.ztodo", name: "zTodo", icon: icon)
            }
            if systemOnly && path.hasPrefix("/Applications/") && !path.hasSuffix("/Safari.app") { return nil }
            guard let bundle = Bundle(path: path), let id = bundle.bundleIdentifier, seen.insert(id).inserted
            else { return nil }
            let url = URL(fileURLWithPath: path)
            let name = url.deletingPathExtension().lastPathComponent
            return OrbitItem(
                id: id, name: name,
                icon: NSWorkspace.shared.icon(forFile: url.resolvingSymlinksInPath().path))
        }
    }
}
