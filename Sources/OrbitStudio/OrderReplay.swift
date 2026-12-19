import Foundation
import OrbitCore

/// Synthetic paths only. Does not inspect NSWorkspace or read the user's history.
enum OrderReplay {
    private enum Path: String, CaseIterable {
        case toggle, cycle, worksets, pairs, random

        func next(_ step: Int, from current: Int, previous: Int, apps: Int, rng: inout Variation) -> Int {
            let draw = rng.unit()
            let remaining = (0..<apps).filter { $0 != current }
            switch self {
            case .toggle: return 1 - current
            case .cycle: return (current + 1) % 3
            case .worksets:
                if draw < 0.48 { return previous }
                if draw < 0.91 {
                    let base = (step / 30) % 2 * 4
                    let group = remaining.filter { (base..<(base + 4)).contains($0) }
                    return group[Int(rng.unit() * Double(group.count))]
                }
            case .pairs:
                if draw < 0.44 { return previous }
                if draw < 0.90 { return (current + 1) % apps }
            case .random: break
            }
            return remaining[Int(rng.unit() * Double(remaining.count))]
        }
    }

    private struct Tally {
        var total = 0, presses = 0, two = 0, three = 0
        mutating func record(_ cost: Int) {
            total += 1
            presses += cost
            if cost <= 2 { two += 1 }
            if cost <= 3 { three += 1 }
        }
        var csv: String {
            let n = Double(total)
            return String(
                format: "%d,%.3f,%.2f,%.2f", total, Double(presses) / n,
                100 * Double(two) / n, 100 * Double(three) / n)
        }
    }

    static func run() {
        let options: [SwitchOrder] = [.fixed, .recent, .smart]
        print("apps,scenario,order,switches,mean_tabs,within_two_pct,within_three_pct")
        for count in [12, 30] {
            for path in Path.allCases {
                var totals = [SwitchOrder: Tally]()
                for run in 0..<32 {
                    var rng = Variation("order-\(count)-\(path.rawValue)-\(run)")
                    var roster = (0..<count).map(String.init)
                    for index in stride(from: count - 1, through: 2, by: -1) {
                        roster.swapAt(index, 1 + Int(rng.unit() * Double(index)))
                    }
                    var history = AppHistory()
                    history.reconcile(roster, shortEdge: 900)
                    history.activated("0")
                    var previous = 0, current = 1
                    for step in 0..<302 {
                        history.activated(String(current))
                        let target = path.next(
                            step, from: current, previous: previous, apps: count, rng: &rng)
                        // Allow every option the same short initial history.
                        if step >= 2 {
                            for mode in options {
                                var session = SwitchSession(
                                    history: history, current: String(current), shortEdge: 900,
                                    now: Double(step), order: mode)!
                                precondition(session.key == String(previous))
                                var cost = 1
                                while session.key != String(target) && cost <= count {
                                    session.step(1)
                                    cost += 1
                                }
                                precondition(cost <= count)
                                totals[mode, default: Tally()].record(cost)
                            }
                        }
                        previous = current
                        current = target
                    }
                }
                for mode in options {
                    print("\(count),\(path.rawValue),\(mode.rawValue),\(totals[mode]!.csv)")
                }
            }
        }
    }
}
