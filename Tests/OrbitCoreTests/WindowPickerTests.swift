import OrbitCore
import Testing

@Test("A count alone never changes the app target, even with one working session")
func sessionSelection() throws {
    #expect(WindowPicker(sessions: []) == nil)
    var picker = try #require(
        WindowPicker(sessions: [.init(title: "   Review\nchanges  ", isWorking: true)]))
    #expect(picker.count == 1)
    #expect(picker.sessionCount == 1)
    #expect(picker.rows[0].title == "Review changes")
    #expect(picker.selectedTarget == nil)
    #expect(picker.rows[0].isWorking)
    picker.step(1)
    #expect(picker.selectedTarget == .session(0))
    picker.step(-1)
    #expect(picker.selectedTarget == .session(0))
}

@Test("Duplicate chat names and asynchronously loaded window titles retain their original handles")
func mixedDestinations() throws {
    let native = try #require(WindowPicker(minimized: [false, true]))
    let combined = try #require(
        WindowPicker(
            sessions: [
                .init(title: "Build", isWorking: true), .init(title: "Build", isWorking: false),
            ], windows: native))
    #expect(combined.count == 4)
    #expect(combined.sessionCount == 2)
    #expect(combined.selectedTarget == nil)
    var picker = combined
    picker.step(1)
    #expect(picker.selectedTarget == .session(0))
    picker.step(1)
    #expect(picker.selectedTarget == .session(1))
    picker.setTitles(["Build"])
    #expect(picker.rows[2].title.isEmpty)
    picker.setTitles(["Build — Editor", "Docs — Editor"])
    #expect(picker.rows.map(\.title) == ["Build", "Build", "Build — Editor", "Docs — Editor"])
    #expect(picker.rows[2].shortTitle == "Build")
    picker.step(1)
    #expect(picker.selectedTarget == .window(0))
    picker.step(1)
    #expect(picker.selectedTarget == .window(1))
    #expect(picker.rows[3].isMinimized)
    picker.step(1)
    #expect(picker.selectedTarget == .session(0))
    picker = combined
    picker.step(-1)
    #expect(picker.selectedTarget == .window(1))
    picker = combined
    picker.step(2)
    #expect(picker.selectedTarget == .session(1))
    #expect(WindowPicker(sessions: [], windows: native) == native)
}

@Test("Window selection is opt-in and never inserts app slots")
func singleAppWindows() throws {
    var history = AppHistory()
    history.reconcile(["Editor"])
    #expect(SwitchSession(history: history, current: "Editor", shortEdge: 820, now: 0) == nil)
    let session = try #require(
        SwitchSession(history: history, current: "Editor", shortEdge: 820, now: 0, allowSingleApp: true))
    #expect(!session.revealed)
    #expect(session.ids == ["Editor"])
    #expect(session.key == "Editor")
    history.reconcile(["Editor", "Music", "Finder"])
    history.activated("Finder")
    history.activated("Editor")
    for mode in SwitchOrder.allCases {
        let plain = try #require(
            SwitchSession(history: history, current: "Editor", shortEdge: 820, now: 0, order: mode))
        let enabled = try #require(
            SwitchSession(
                history: history, current: "Editor", shortEdge: 820, now: 0, order: mode, allowSingleApp: true
            ))
        #expect(plain.ids == enabled.ids)
        #expect(plain.selected == enabled.selected)
        #expect(enabled.key == "Finder")
    }
}

@Test("Only multiple windows show a count. An arrow selects the next or previous window")
func windowSelection() throws {
    #expect(WindowPicker(minimized: []) == nil)
    #expect(WindowPicker(minimized: [true]) == nil)
    for direction in [-1, 1] {
        var pair = try #require(WindowPicker(minimized: [false, true]))
        #expect(pair.selected == nil)
        #expect(pair.rows.allSatisfy { $0.title.isEmpty })
        #expect(pair.visibleRows(capacity: 4).isEmpty)
        pair.step(direction)
        #expect(pair.selected == 1)
        pair.step(direction)
        #expect(pair.selected == 0)
    }
    var picker = try #require(WindowPicker(minimized: [false, false, true]))
    picker.step(0)
    #expect(picker.selected == 0)
    picker.step(-1)
    #expect(picker.selected == 2)
    picker.step(2)
    picker.select(-1)
    picker.select(3)
    #expect(picker.selected == 1)
}

@Test("Late, missing and duplicate titles cannot change the selected handle")
func windowNames() throws {
    var picker = try #require(WindowPicker(minimized: [false, false, false, true]))
    picker.step(2)
    picker.setTitles(["Short", "List"])
    #expect(picker.rows.allSatisfy { $0.title.isEmpty })
    picker.setTitles(["  abc\ndef ", "", "abc def", " \n"])
    #expect(picker.rows.map(\.title) == ["abc def", "", "abc def", ""])
    #expect(picker.selected == 2)
    #expect(picker.rows[3].isMinimized)
    picker.setTitles(["Project 1 — Editor", "Project 2 — Editor", "Notes | April", "Notes | May"])
    #expect(picker.rows.map(\.shortTitle) == ["Project 1", "Project 2", "April", "May"])
    #expect(picker.rows[0].title == "Project 1 — Editor")
    picker.setTitles(["First", "Second", "Third", "Fourth"])
    #expect(picker.rows.allSatisfy { $0.shortTitle == nil })
    #expect(picker.rows[3].isMinimized)
}

@Test("Window rows stay under the pointer until their page changes")
func windowPages() throws {
    for count in [2, 3, 7, 12, 33, 101] {
        var picker = try #require(WindowPicker(minimized: Array(repeating: false, count: count)))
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
