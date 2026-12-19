import Foundation

/// Only the snapshot changes. The physical dial always moves one slot per key.
public enum SwitchOrder: String, CaseIterable, Sendable {
    case smart, recent, fixed
    public static let standard: Self = .smart
}

/// Sparse, directional counters for actual foreground changes, never for
/// highlighted icons. A sequence number lets inactive pairs fade without a timer.
struct AppPairs: Sendable {
    // Cap individual habits so a long two-app loop cannot dominate a new task.
    // After 192 other switches even a saturated pair loses its ranking bonus.
    private static let halfLife = 192
    private static let maximum = 3.0
    private static let minimum = 1.5

    private struct Pair: Hashable, Sendable {
        let source: String
        let destination: String
    }

    private struct Evidence: Sendable {
        let last: Int
        let strength: Double

        func weight(at now: Int) -> Double {
            let age = now - last
            guard age < 2 * halfLife else { return 0 }
            return strength * exp2(-Double(age) / Double(halfLife))
        }
    }

    private var counters = [Pair: Evidence]()
    private var lastApp: String?
    private var clock = 0

    mutating func observe(_ id: String) {
        guard lastApp != id else { return }
        defer { lastApp = id }
        guard let previous = lastApp else { return }
        clock += 1
        let key = Pair(source: previous, destination: id)
        let prior = counters[key]?.weight(at: clock) ?? 0
        counters[key] = Evidence(last: clock, strength: min(Self.maximum, prior + 1))
        if clock.isMultiple(of: 32) {
            counters = counters.filter { clock - $0.value.last < 2 * Self.halfLife }
        }
    }

    /// The previous app is outside this list. A single coincidental switch
    /// cannot displace a more recent app. Equal scores keep recency order.
    func rank(_ candidates: [String], from current: String) -> [String] {
        guard candidates.count > 1, !counters.isEmpty else { return candidates }
        var matched = false
        let scored = candidates.enumerated().map { index, app in
            let pair = Pair(source: current, destination: app)
            let weight = counters[pair]?.weight(at: clock) ?? 0
            let bonus = weight > Self.minimum ? weight : 0
            if bonus > 0 { matched = true }
            return (id: app, index: index, score: Self.minimum / Double(index + 1) + bonus)
        }
        guard matched else { return candidates }
        return scored.sorted {
            $0.score == $1.score ? $0.index < $1.index : $0.score > $1.score
        }.map(\.id)
    }
}
