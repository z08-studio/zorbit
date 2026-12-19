import Foundation
import Testing
@testable import OrbitCore

private let names = ["Editor", "Safari", "zTodo", "Notes", "Mail", "Finder"]
private func seedHistory(_ entries: [String] = names) -> AppHistory {
    var history = AppHistory()
    history.reconcile(entries)
    return history
}

@Test("Switching back and forth never reorders the fixed orbit")
func recencyIsNotPosition() throws {
    var history = seedHistory()
    for i in 0..<100 {
        let current = names[i % 2]
        history.activated(current)
        history.reconcile(Array(names.reversed()))
        let session = try #require(
            SwitchSession(history: history, current: current, shortEdge: 860, now: 0, order: .fixed))
        #expect(session.key == names[(i + 1) % 2])
        #expect(session.ids == names)
    }
}

@Test("Inactive sessions do not draw. Input before reveal is preserved")
func fastInput() throws {
    var session = try #require(
        SwitchSession(history: seedHistory(), current: names[0], shortEdge: 860, now: 1))
    let early = session.reveal(at: 1.119)
    #expect(!early)
    #expect(session.key == "Safari")
    session.step(1)
    #expect(session.key == "zTodo")
    let ready = session.reveal(at: 1.121)
    #expect(ready)
    #expect(session.key == "zTodo")
    let alreadyVisible = session.reveal(at: 2)
    #expect(!alreadyVisible)
    session.step(-1)
    #expect(session.key == "Safari")
    session.step(-2)
    #expect(session.key == "Finder")
    session.step(1)
    #expect(session.key == "Editor")
}

@Test("Current and duplicate entries are handled without force unwrapping a missing target")
func smallLists() throws {
    #expect(SwitchSession(history: seedHistory([]), current: nil, shortEdge: 900, now: 0) == nil)
    let only = seedHistory(["One", "One"])
    #expect(only.order == ["One"])
    #expect(SwitchSession(history: only, current: "One", shortEdge: 900, now: 0) == nil)
    let peek = try #require(
        SwitchSession(history: only, current: "One", shortEdge: 900, now: 0, preview: true))
    #expect(peek.revealed && peek.key == "One")
    let reverse = try #require(
        SwitchSession(
            history: seedHistory(), current: "Editor",
            shortEdge: 900, now: 0, backwards: true))
    #expect(reverse.key == "Finder")
}

@Test("Changing the live roster leaves a held snapshot untouched")
func changingSet() throws {
    var history = seedHistory()
    let held = try #require(SwitchSession(history: history, current: names[0], shortEdge: 860, now: 0))
    history.activated("Calendar")
    history.reconcile(["Finder", "zTodo", "Editor", "Calendar"])
    #expect(held.key == "Safari")
    #expect(held.ids.count == names.count)
    #expect(history.previous(excluding: "Editor") == "Calendar")
    #expect(!history.order.contains("Safari"))
    #expect(Set(history.order) == Set(["Finder", "zTodo", "Editor", "Calendar"]))
}

@Test("A changing mix of launches, exits and activations never loses or duplicates an app")
func rosterChurn() {
    var rng = Variation("orbit-churn")
    var history = AppHistory()
    for _ in 0..<500 {
        let apps = (0..<54).filter { _ in rng.unit() < 0.54 }.map { String($0) }
        if let first = apps.first { history.activated(first) }
        history.reconcile(apps + apps.prefix(4))
        #expect(history.order.count == apps.count)
        #expect(Set(history.order) == Set(apps))
        #expect(Set(history.recent) == Set(apps))
        #expect(history.recent.count == apps.count)
    }
}

@Test("Every target is reachable in both directions on a crowded display")
func paging() throws {
    for capacity in [23, 30, 31, 120] {
        let list = (0..<capacity).map(String.init)
        var h = seedHistory(list)
        h.activated(list.last!)
        h.activated("0")
        var held = try #require(
            SwitchSession(history: h, current: "0", shortEdge: 720, now: 0, order: .fixed))
        #expect(held.key == list.last)
        #expect(held.page == held.layout.pageCount - 1)
        held.turnPage(1)
        #expect(held.page == 0)
        let start = held.key
        for direction in [1, -1] {
            var visited = Set<String>()
            for _ in 0..<capacity { visited.insert(held.key); held.step(direction) }
            #expect(visited == Set(list))
            #expect(held.key == start)
        }
    }
}

@Test("Fallback choices never silently override the system switcher")
func shortcutFallback() {
    for key in Shortcut.allCases {
        let options = key.alternatives()
        #expect(options.first == key)
        #expect(!options.dropFirst().contains(.commandTab))
        #expect(Set(options).count == options.count)
    }
}

@Test("Landscape seeds track the local date and remain stable for the same moment")
func editions() throws {
    let shanghai = try #require(TimeZone(identifier: "Asia/Shanghai"))
    let utc = try #require(TimeZone(secondsFromGMT: 0))
    let iso = ISO8601DateFormatter()
    let date = try #require(iso.date(from: "2026-12-17T16:01:00Z"))
    let here = Edition(date: date, timeZone: shanghai)
    let there = Edition(date: date, timeZone: utc)
    #expect(here.day == 20261218)
    #expect(there.day == 20261217)
    #expect(here.minute == 1)
    #expect(here.light != there.light)
    var a = here.seed, b = Edition(day: 20261218, minute: 1120).seed, c = there.seed
    let first = a.unit()
    let afterSunset = b.unit()
    #expect(first == afterSunset)
    let otherDay = c.unit()
    #expect(first != otherDay)
    #expect(Light.at(0) == Light.at(1440))
    #expect(Light.at(410) != Light.at(1120))
}

@Test("Removing a single app never moves a survivor more than one slot")
func nearbyAfterExit() {
    for count in 4...24 {
        let ids = (0..<count).map(String.init)
        for removed in 0..<count {
            var h = seedHistory(ids)
            var remainder = ids
            remainder.remove(at: removed)
            h.reconcile(remainder)
            let step = 1.0 / Double(count - 1)
            let worst =
                h.order.enumerated().map { newIndex, id in
                    let old = Double(Int(id)!) / Double(count)
                    let now = Double(newIndex) / Double(count - 1)
                    return abs((old - now).remainder(dividingBy: 1))
                }.max() ?? 0
            if worst > step + 1e-8 {
                Issue.record("Removed \(removed) of \(count). Displacement \(worst) exceeded \(step).")
                return
            }
        }
    }
}

@Test("Surviving apps retain cyclic order through simultaneous exits and launches")
func clockwiseAfterChanges() {
    var rng = Variation("position-invariant")
    var history = seedHistory([])
    for _ in 0..<1000 {
        let next = (0..<29).filter { _ in rng.unit() < 0.62 }.map(String.init)
        let old = history.order
        let shared = Set(old).intersection(next)
        history.reconcile(next)
        let before = old.filter { shared.contains($0) }
        let after = history.order.filter { shared.contains($0) }
        guard let first = before.first, let start = after.firstIndex(of: first) else { continue }
        if before != Array(after[start...] + after[..<start]) {
            Issue.record("The order changed from \(before) to \(after).")
            return
        }
    }
}

@Test("Command override only consumes matching shortcuts and their paired releases")
func commandRouting() {
    var gate = OverrideGesture()
    func event(
        _ key: OverrideGesture.Key, down: Bool = true, cmd: Bool = false,
        shift: Bool = false, extra: Bool = false, active: Bool = false
    ) -> OverrideGesture.Outcome {
        gate.route(key, down: down, command: cmd, shift: shift, otherModifiers: extra, switching: active)
    }
    #expect(event(.tab) == .pass)
    #expect(event(.tab, down: false) == .pass)
    #expect(event(.escape) == .pass)
    #expect(event(.tab, cmd: true, extra: true) == .pass)
    #expect(event(.tab, cmd: true) == .choose(backwards: false))
    #expect(event(.tab, down: false) == .consume)
    #expect(event(.tab, down: false) == .pass)
    #expect(event(.tab, cmd: true, shift: true, active: true) == .choose(backwards: true))
    #expect(event(.escape, cmd: true, extra: true, active: true) == .pass)
    #expect(event(.escape, active: true) == .cancel)
    #expect(event(.escape, down: false) == .consume)
    #expect(event(.tab, down: false) == .consume)
}

@Test("Consecutive dates produce different printed compositions in the same collection")
func printingCycle() {
    let editions = (18...20).map { Edition(day: 20261200 + $0, minute: 1120) }
    #expect(editions[0].composition == .ridge)
    #expect(editions[1].composition == .inlet)
    #expect(editions[2].composition == .eclipse)
}

@Test("Splitting or merging pages preserves the directions of surviving apps")
func stableBearings() throws {
    let edge: CGFloat = 900
    let capacity = OrbitLayout(count: 1, shortEdge: edge).capacity
    for (oldSize, newSize) in [(12, 30), (capacity, capacity + 1), (capacity * 2, capacity * 2 + 1)] {
        let ids = (0..<newSize).map(String.init)
        let initial = Array(ids.prefix(oldSize))
        var history = seedHistory(initial)
        let before = OrbitLayout(count: oldSize, shortEdge: edge)
        let after = OrbitLayout(count: newSize, shortEdge: edge)
        history.activated(initial[4])
        history.reconcile(ids, shortEdge: edge)
        let meeting = history.order
        #expect(Set(meeting) == Set(ids))
        #expect(history.previous(excluding: nil) == initial[4])
        let maxDrift = 2 * CGFloat.pi / CGFloat(after.pages.last!.count)
        for (idx, id) in initial.enumerated() {
            let next = try #require(meeting.firstIndex(of: id))
            let drift = (before.angle(of: idx) - after.angle(of: next)).remainder(dividingBy: 2 * .pi)
            #expect(abs(drift) <= maxDrift + 1e-8)
        }
        history.reconcile(Array(ids.reversed()), shortEdge: edge)
        #expect(history.order == meeting)
        history.reconcile(initial, shortEdge: edge)
        #expect(Set(history.order) == Set(initial))
        for (idx, id) in meeting.enumerated() {
            guard let next = history.order.firstIndex(of: id) else { continue }
            let drift = (after.angle(of: idx) - before.angle(of: next)).remainder(dividingBy: 2 * .pi)
            #expect(abs(drift) <= maxDrift + 1e-8)
        }
    }
}

@Test("Merged bearings follow clock order on all screen sizes")
func angularOrdering() {
    for edge: CGFloat in [360, 560, 760, 1080] {
        for count in 1...120 {
            let layout = OrbitLayout(count: count, shortEdge: edge)
            let order = layout.angularOrder
            #expect(Set(order) == Set(0..<count))
            let bearings = order.map(layout.angle)
            #expect(bearings == bearings.sorted())
        }
    }
}
