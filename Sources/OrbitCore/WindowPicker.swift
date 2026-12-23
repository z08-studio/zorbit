import Foundation

/// A window index belongs to one frozen set of handles for one selected app.
/// A visible count alone never changes an ordinary app activation into a window action.
public struct WindowPicker: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        public let isMinimized: Bool
        public fileprivate(set) var title = ""
        public fileprivate(set) var shortTitle: String?
    }

    public private(set) var rows: [Row]
    public private(set) var selected: Int?
    public var count: Int { rows.count }

    public init?(minimized: [Bool]) {
        guard minimized.count > 1 else { return nil }
        rows = minimized.map { Row(isMinimized: $0) }
    }

    /// The first slot is the app's main window when available. With two windows,
    /// either arrow gets to the other one in a single keystroke. A click opens at 0.
    public mutating func step(_ delta: Int) {
        selected = wrapped((selected ?? 0) + delta, by: count)
    }

    public mutating func select(_ index: Int) {
        guard rows.indices.contains(index) else { return }
        selected = index
    }

    public mutating func setTitles(_ names: [String]) {
        guard names.count == count else { return }
        let titles = names.map {
            $0.components(separatedBy: .newlines).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // A browser or editor often repeats the site or project in every title.
        // When space is tight prefer a unique component over identical ellipses.
        let parts = titles.map { $0.split(separator: /\s[—–|·-]\s/).map(String.init) }
        var uses = [String: Int]()
        for row in parts {
            for part in Set(row) { uses[part, default: 0] += 1 }
        }
        for (index, parts) in parts.enumerated() {
            rows[index].title = titles[index]
            let sharesComponent = parts.contains { uses[$0] != 1 }
            rows[index].shortTitle = sharesComponent ? parts.first { uses[$0] == 1 } : nil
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
