import Foundation

/// The center list is one frozen snapshot. Each index is local to its own
/// source, even when sessions and native windows share the same list.
public struct WindowPicker: Equatable, Sendable {
    public enum Target: Equatable, Sendable {
        case window(Int)
        case session(Int)
    }

    public struct Session: Equatable, Sendable {
        public let title: String
        public let isWorking: Bool

        public init(title: String, isWorking: Bool) {
            self.title = title
            self.isWorking = isWorking
        }
    }

    public struct Row: Equatable, Sendable {
        public let target: Target
        public let isMinimized: Bool
        public let isWorking: Bool
        public fileprivate(set) var title = ""
        public fileprivate(set) var shortTitle: String?
    }

    public private(set) var rows: [Row]
    public private(set) var selected: Int?
    public let sessionCount: Int
    public var selectedTarget: Target? { selected.map { rows[$0].target } }
    public var count: Int { rows.count }

    public init?(minimized: [Bool]) {
        guard minimized.count > 1 else { return nil }
        sessionCount = 0
        rows = minimized.enumerated().map {
            Row(target: .window($0.offset), isMinimized: $0.element, isWorking: false)
        }
    }

    public init?(sessions: [Session], windows: WindowPicker? = nil) {
        if sessions.isEmpty {
            guard let windows else { return nil }
            self = windows
            return
        }
        guard (windows?.sessionCount ?? 0) == 0 else { return nil }
        sessionCount = sessions.count
        rows =
            sessions.enumerated().map { index, session in
                Row(
                    target: .session(index), isMinimized: false, isWorking: session.isWorking,
                    title: Self.singleLine(session.title))
            } + (windows?.rows ?? [])
    }

    /// The first slot is the app's main window when available. With two windows,
    /// either arrow gets to the other one in a single keystroke. A click opens at 0.
    public mutating func step(_ delta: Int) {
        // The first session is the highest-priority destination. A native
        // window list instead starts with the window already in front.
        let start = sessionCount > 0 && delta > 0 ? -1 : 0
        selected = wrapped((selected ?? start) + delta, by: count)
    }

    public mutating func select(_ index: Int) {
        guard rows.indices.contains(index) else { return }
        selected = index
    }

    private static func singleLine(_ name: String) -> String {
        name.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Native window titles arrive asynchronously, after the first arrow.
    public mutating func setTitles(_ names: [String]) {
        guard names.count == count - sessionCount else { return }
        let titles = names.map(Self.singleLine)
        // A browser or editor often repeats the site or project in every title.
        // When space is tight prefer a unique component over identical ellipses.
        let parts = titles.map { $0.split(separator: /\s[—–|·-]\s/).map(String.init) }
        var uses = [String: Int]()
        for row in parts {
            for part in Set(row) { uses[part, default: 0] += 1 }
        }
        for (index, parts) in parts.enumerated() {
            rows[sessionCount + index].title = titles[index]
            let sharesComponent = parts.contains { uses[$0] != 1 }
            rows[sessionCount + index].shortTitle = sharesComponent ? parts.first { uses[$0] == 1 } : nil
        }
    }

    /// Keep the rows under the pointer stationary until the selection leaves the page.
    public func visibleRows(capacity: Int) -> Range<Int> {
        guard let selected, capacity > 0 else { return 0..<0 }
        let pages = (count + capacity - 1) / capacity
        let page = selected * pages / count
        func start(_ p: Int) -> Int { (p * count + pages - 1) / pages }
        return start(page)..<start(page + 1)
    }
}
