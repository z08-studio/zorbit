import Foundation

/// The live list and the user's prior focus are distinct from the order of the dial.
public struct AppHistory: Sendable {
    public private(set) var order: [String] = []
    public private(set) var recent: [String] = []
    private var pairs = AppPairs()
    public init() {}

    public mutating func forgetPairs() { pairs = AppPairs() }

    public mutating func activated(_ id: String, learning: Bool = true) {
        if learning { pairs.observe(id) }
        if recent.first == id { return }
        recent.removeAll { $0 == id }
        recent.insert(id, at: 0)
    }

    /// Fill the nearest empty slots when launching new apps, preserving directions.
    public mutating func reconcile(_ rankedIDs: [String], shortEdge: CGFloat? = nil) {
        var seen = Set<String>()
        let ranked = rankedIDs.filter { seen.insert($0).inserted }
        recent.removeAll { !seen.contains($0) }
        let known = Set(recent)
        recent += ranked.filter { !known.contains($0) }
        if seen.count == order.count && seen == Set(order) { return }
        guard !order.isEmpty, !ranked.isEmpty else { order = ranked; return }
        let count = ranked.count
        // A page split must not double every app's angle. Match the two sets of
        // positions by bearing at this boundary, then restore Tab's page order.
        var destination: [Int]?
        if let shortEdge, order.count != count {
            let old = OrbitLayout(count: order.count, shortEdge: shortEdge)
            let new = OrbitLayout(count: count, shortEdge: shortEdge)
            if old.pageCount != new.pageCount {
                order = old.angularOrder.map { order[$0] }
                destination = new.angularOrder
            }
        }
        var slots = [String?](repeating: nil, count: count)
        let previous = Set(order)
        var additions = ranked.filter { !previous.contains($0) }.makeIterator()
        if count >= order.count {
            // With more slots than survivors nearest rounding cannot collide.
            for (i, key) in order.enumerated() where seen.contains(key) {
                let nearest = Int((Double(i * count) / Double(order.count)).rounded()) % count
                slots[nearest] = key
            }
            for i in slots.indices where slots[i] == nil { slots[i] = additions.next() }
        } else {
            // Replace departed entries first. Rotate the resulting cycle together
            // by its average offset, retaining the clockwise order of all survivors.
            var cycle = [String]()
            var shiftSum = 0.0
            var kept = 0
            for (i, key) in order.enumerated() {
                if seen.contains(key) {
                    let desired = Double(i * count) / Double(order.count)
                    shiftSum += desired - Double(cycle.count)
                    kept += 1
                    cycle.append(key)
                } else if let new = additions.next() {
                    cycle.append(new)
                }
            }
            let rotation = Int((shiftSum / Double(max(1, kept))).rounded())
            for (i, key) in cycle.enumerated() {
                slots[wrapped(i + rotation, by: count)] = key
            }
        }
        if let destination {
            var physical = [String?](repeating: nil, count: count)
            for index in slots.indices { physical[destination[index]] = slots[index] }
            slots = physical
        }
        order = slots.compactMap { $0 }
    }

    public func previous(excluding current: String?) -> String? { recent.first { $0 != current } }

    public func arranged(for mode: SwitchOrder, current: String?) -> [String] {
        guard mode != .fixed else { return order }
        // An activation can arrive before the next workspace reconciliation.
        // Keep only live entries and never seed the counters from window order.
        let live = Set(order)
        let ranked = recent.filter { live.contains($0) && $0 != current }
        guard let current, live.contains(current) else { return ranked }
        guard mode == .smart, let previous = ranked.first, ranked.count > 2 else {
            return [current] + ranked
        }
        return [current, previous] + pairs.rank(Array(ranked.dropFirst()), from: current)
    }
}

public struct SwitchSession: Sendable {
    public static let revealDelay = 0.12
    public let ids: [String]
    public let layout: OrbitLayout
    public let started: TimeInterval
    public private(set) var selected: Int
    public private(set) var revealed: Bool
    public var key: String { ids[selected] }
    public var page: Int { layout.page(of: selected) }

    public init?(
        history: AppHistory, current: String?, shortEdge: CGFloat,
        now: TimeInterval, backwards: Bool = false, preview: Bool = false, order: SwitchOrder = .standard,
        allowSingleApp: Bool = false
    ) {
        let list = history.arranged(for: order, current: current)
        guard !list.isEmpty else { return nil }
        let initial =
            history.recent.first { $0 != current && list.contains($0) }
            ?? (preview || allowSingleApp ? list.first : nil)
        guard let initial, let selected = list.firstIndex(of: initial) else { return nil }
        self.ids = list
        self.layout = OrbitLayout(count: list.count, shortEdge: shortEdge)
        self.selected = selected
        self.started = now
        self.revealed = preview
        if backwards && list.count > 2 {
            self.step(-1)
            if self.key == current { self.step(-1) }
        }
    }

    @discardableResult
    public mutating func reveal(at now: TimeInterval) -> Bool {
        guard !revealed, now >= started + Self.revealDelay else { return false }
        revealed = true
        return true
    }

    public mutating func step(_ delta: Int) { selected = wrapped(selected + delta, by: ids.count) }
    /// All clients resolve the session in this one order. Refuse a partial
    /// mapping: otherwise a missing target could shift the next app under it.
    public func entries<Value>(from byID: [String: Value]) -> [Value]? {
        guard byID.count == ids.count else { return nil }
        let result = ids.compactMap { byID[$0] }
        return result.count == ids.count ? result : nil
    }

    public mutating func turnPage(_ delta: Int) { selected = layout.turned(from: selected, pages: delta) }
    public mutating func select(_ index: Int) {
        if ids.indices.contains(index) { selected = index }
    }
}
