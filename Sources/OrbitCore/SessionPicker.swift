import Foundation

/// Each row keeps its index in the provider's frozen snapshot. Identical titles
/// are valid and must never be used to identify the session to open.
public struct SessionPicker: Equatable, Sendable {
    public struct Session: Equatable, Sendable {
        public let title: String
        public let isWorking: Bool

        public init(title: String, isWorking: Bool) {
            self.title = title
            self.isWorking = isWorking
        }
    }

    public let rows: [Session]
    public private(set) var selected: Int?
    public var count: Int { rows.count }

    public init?(_ sessions: [Session]) {
        guard !sessions.isEmpty else { return nil }
        rows = sessions.map { session in
            let title = session.title.components(separatedBy: .newlines).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Session(title: title, isWorking: session.isWorking)
        }
    }

    /// Down and a click on the count open at the first session. Up opens at the last.
    public mutating func step(_ delta: Int) {
        let start = delta > 0 ? -1 : 0
        selected = wrapped((selected ?? start) + delta, by: count)
    }

    public mutating func select(_ index: Int) {
        guard rows.indices.contains(index) else { return }
        selected = index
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
