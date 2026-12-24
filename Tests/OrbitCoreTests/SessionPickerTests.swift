import OrbitCore
import Testing

@Test("A count alone never changes the app target, even with one working session")
func sessionSelection() throws {
    #expect(SessionPicker([]) == nil)
    var picker = try #require(
        SessionPicker([.init(title: "   Review\nchanges  ", isWorking: true)]))
    #expect(picker.count == 1)
    #expect(picker.rows[0].title == "Review changes")
    #expect(picker.selected == nil)
    #expect(picker.rows[0].isWorking)
    picker.step(1)
    #expect(picker.selected == 0)
    picker.step(-1)
    #expect(picker.selected == 0)
}

@Test("Duplicate session titles keep separate indices in both directions")
func duplicateSessionTitles() throws {
    let first = SessionPicker.Session(title: "Review", isWorking: true)
    let snapshot = try #require(SessionPicker([first, .init(title: "Review", isWorking: false)]))
    var picker = snapshot
    picker.step(1)
    #expect(picker.selected == 0)
    picker.step(1)
    #expect(picker.selected == 1)
    picker.select(2)
    picker.select(-1)
    #expect(picker.selected == 1)
    picker.step(1)
    #expect(picker.selected == 0)
    picker = snapshot
    picker.step(-1)
    #expect(picker.selected == 1)
    picker = snapshot
    picker.step(0)
    #expect(picker.selected == 0)
    picker = snapshot
    picker.step(2)
    #expect(picker.selected == 1)
    #expect(snapshot.selected == nil)
}

@Test("Session selection can start with ChatGPT alone and never adds app slots")
func singleAppSessions() throws {
    var history = AppHistory()
    history.reconcile(["ChatGPT"])
    #expect(SwitchSession(history: history, current: "ChatGPT", shortEdge: 820, now: 0) == nil)
    let session = try #require(
        SwitchSession(history: history, current: "ChatGPT", shortEdge: 820, now: 0, allowSingleApp: true))
    #expect(!session.revealed)
    #expect(session.ids == ["ChatGPT"])
    #expect(session.key == "ChatGPT")
    history.reconcile(["ChatGPT", "Music", "Finder"])
    history.activated("Finder")
    history.activated("ChatGPT")
    for mode in SwitchOrder.allCases {
        let plain = try #require(
            SwitchSession(history: history, current: "ChatGPT", shortEdge: 820, now: 0, order: mode))
        let enabled = try #require(
            SwitchSession(
                history: history, current: "ChatGPT", shortEdge: 820, now: 0, order: mode,
                allowSingleApp: true
            ))
        #expect(plain.ids == enabled.ids)
        #expect(plain.selected == enabled.selected)
        #expect(enabled.key == "Finder")
    }
}

@Test("Session rows stay under the pointer until their page changes")
func sessionPages() throws {
    for count in [2, 3, 7, 12, 33, 101] {
        var picker = try #require(
            SessionPicker(Array(repeating: .init(title: "Example", isWorking: false), count: count)))
        for capacity in 2...6 {
            for index in 0..<count {
                picker.select(index)
                let visible = picker.visibleRows(capacity: capacity)
                #expect(visible.contains(index))
                #expect(visible.count <= capacity)
                if capacity >= 3 { #expect(visible.count >= 2) }
                #expect(visible.upperBound <= count)
                for hover in visible {
                    picker.select(hover)
                    #expect(picker.visibleRows(capacity: capacity) == visible)
                }
            }
        }
    }
}
