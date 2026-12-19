import Foundation
import Testing
@testable import OrbitCore

private let tools = ["Writer", "Calendar", "Files", "Browser", "Photos", "Chat", "Notes", "Mail"]

private func observed(_ path: [String]) -> AppHistory {
    var history = AppHistory()
    history.reconcile(tools)
    for app in path { history.activated(app) }
    return history
}

private let pairedPath = [
    "Writer", "Browser", "Writer", "Browser", "Notes", "Chat", "Writer",
]

@Test("A label and its process stay together in every mode, or a stale snapshot is refused")
func selectionAndTargetMatch() throws {
    let history = observed(pairedPath)
    var processes = Dictionary(
        uniqueKeysWithValues: tools.enumerated().map { ($0.element, 10_000 + $0.offset) })
    for mode in SwitchOrder.allCases {
        var session = try #require(
            SwitchSession(
                history: history, current: "Writer", shortEdge: 900, now: 0, order: mode))
        let entries = try #require(session.entries(from: processes))
        for _ in tools {
            #expect(entries[session.selected] == processes[session.key])
            session.step(1)
        }
        if mode == .smart {
            session.step(1)
            #expect(entries[session.selected] == processes["Browser"])
        }
    }
    let session = try #require(SwitchSession(history: history, current: "Writer", shortEdge: 900, now: 0))
    processes.removeValue(forKey: "Browser")
    #expect(session.entries(from: processes) == nil)
    processes["Replacement"] = 20_000
    #expect(session.entries(from: processes) == nil)
}

@Test("First press stays previous, second uses a repeated outgoing pair and third continues by recency")
func priorAndPartner() throws {
    let history = observed(pairedPath)
    var session = try #require(SwitchSession(history: history, current: "Writer", shortEdge: 900, now: 0))
    #expect(session.ids == ["Writer", "Chat", "Browser", "Notes", "Calendar", "Files", "Photos", "Mail"])
    #expect(session.layout.angle(of: 0) == 0)
    #expect(session.key == "Chat")
    session.step(1)
    #expect(session.key == "Browser")
    session.step(1)
    #expect(session.key == "Notes")
    session.step(-1)
    #expect(session.key == "Browser")
    #expect(!session.revealed)
    #expect(
        history.arranged(for: .recent, current: "Writer").prefix(4) == ["Writer", "Chat", "Notes", "Browser"])
    #expect(history.arranged(for: .fixed, current: "Writer") == tools)
}

@Test("One transition, repeated notifications or repeated cancelled selections cannot promote an app")
func noAccidentalLearning() throws {
    var history = observed(["Writer", "Browser", "Notes", "Chat", "Writer"])
    let recent = history.recent
    for _ in 0..<100 {
        history.activated("Writer")
        var session = try #require(SwitchSession(history: history, current: "Writer", shortEdge: 800, now: 0))
        session.select(3)
        session.step(1)
        #expect(session.ids == recent)
    }
    #expect(history.arranged(for: .smart, current: "Writer") == recent)
}

@Test("The destination depends on the source, not on global popularity or the reverse path")
func directedLearning() {
    let history = observed([
        "Browser", "Writer", "Calendar", "Browser", "Writer", "Mail", "Browser", "Notes", "Chat", "Writer",
    ])
    #expect(history.arranged(for: .smart, current: "Writer").prefix(3) == ["Writer", "Chat", "Notes"])
}

@Test("A saturated habit expires, and disabling predictions can clear them immediately")
func learnedPairsFade() {
    var history = observed(
        Array(repeating: ["Writer", "Browser"], count: 20).flatMap { $0 } + ["Notes", "Chat", "Writer"])
    #expect(history.arranged(for: .smart, current: "Writer")[2] == "Browser")
    var reset = history
    reset.forgetPairs()
    for app in pairedPath { reset.activated(app, learning: false) }
    #expect(reset.arranged(for: .smart, current: "Writer") == reset.recent)
    for _ in 0..<97 {
        history.activated("Notes")
        history.activated("Chat")
    }
    history.activated("Writer")
    #expect(history.arranged(for: .smart, current: "Writer") == history.recent)
}

@Test("A held order survives background changes, and a removed app never appears in a new session")
func frozenCandidates() throws {
    var history = observed(pairedPath)
    let frozen = try #require(SwitchSession(history: history, current: "Writer", shortEdge: 800, now: 1))
    history.activated("Editor")
    history.reconcile(["Editor", "Notes", "Chat", "Writer"])
    let next = try #require(SwitchSession(history: history, current: "Editor", shortEdge: 800, now: 2))
    #expect(frozen.ids[2] == "Browser")
    #expect(frozen.key == "Chat")
    #expect(next.ids == ["Editor", "Writer", "Chat", "Notes"])
    #expect(next.key == "Writer")
}

@Test("One or two tabs suffice through a three-app cycle with 30 running apps")
func shortCycleOnLargeDial() throws {
    let apps = (0..<30).map(String.init)
    var history = AppHistory()
    history.reconcile(apps)
    let sequence = ["0", "17", "26"]
    for step in 0..<150 {
        let app = sequence[step % 3]
        history.activated(app)
        if step < 2 { continue }
        var session = try #require(SwitchSession(history: history, current: app, shortEdge: 900, now: 0))
        #expect(session.key == sequence[(step + 2) % 3])
        #expect(session.page == 0)
        session.step(1)
        #expect(session.key == sequence[(step + 1) % 3])
        #expect(session.page == 0)
    }
}

@Test("Every mode preserves all candidates and the previous app across changing workspaces")
func stableTargetAndReachability() throws {
    var history = AppHistory()
    var rng = Variation("changing-workspace")
    for trial in 0..<250 {
        let apps = (0..<60).filter { _ in rng.unit() < 0.5 }.map(String.init)
        let current = apps[Int(rng.unit() * Double(apps.count))]
        history.activated(current)
        history.reconcile(apps + apps.prefix(3), shortEdge: 620)
        for mode in SwitchOrder.allCases {
            var session = try #require(
                SwitchSession(
                    history: history, current: current, shortEdge: 620, now: Double(trial), order: mode))
            #expect(session.key == history.previous(excluding: current))
            #expect(session.ids.count == apps.count)
            #expect(Set(session.ids) == Set(apps))
            let initial = session.selected
            for i in 0..<apps.count {
                if session.selected != (initial + i) % apps.count {
                    Issue.record("Skipped a slot in \(mode).")
                    return
                }
                session.step(1)
            }
            #expect(session.selected == initial)
            session.step(-1)
            session.step(1)
            #expect(session.selected == initial)
        }
    }
}

@Test("Two-app return, initial reverse, preview and an unknown foreground all have a valid selection")
func orderEntryPoints() throws {
    let history = observed(pairedPath)
    for mode in SwitchOrder.allCases {
        let reverse = try #require(
            SwitchSession(
                history: history, current: "Writer", shortEdge: 900, now: 0, backwards: true, order: mode))
        #expect(reverse.key != "Writer")
        let unknown = try #require(
            SwitchSession(history: history, current: nil, shortEdge: 900, now: 0, order: mode))
        #expect(unknown.key == "Writer")
        var pair = history
        pair.reconcile(["Writer", "Chat"])
        let two = try #require(
            SwitchSession(
                history: pair, current: "Writer", shortEdge: 900, now: 0, backwards: true, order: mode))
        #expect(two.key == "Chat")
        pair.reconcile(["Writer"])
        #expect(SwitchSession(history: pair, current: "Writer", shortEdge: 900, now: 0, order: mode) == nil)
        let preview = try #require(
            SwitchSession(
                history: pair, current: "Writer", shortEdge: 900, now: 0, preview: true, order: mode))
        #expect(preview.key == "Writer")
    }
}
