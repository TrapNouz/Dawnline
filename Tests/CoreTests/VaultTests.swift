import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()
private let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9))!
private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
}

/// Dawnline with a vault, synced the way the app does it.
struct Bench {
    enum Outcome: CaseIterable { case saved, notSaved, closedBeforeSaving }

    var data: AppData
    var tasks: String?
    var routine: String?

    init(_ data: AppData = AppData(), tasks: String? = nil, routine: String? = nil) {
        self.data = data
        self.data.vault = VaultLink(bookmark: Data(), name: "Notes")
        self.tasks = tasks
        self.routine = routine
    }

    /// `meanwhile` is something done in Dawnline while the notes are being saved.
    mutating func sync(_ outcome: Outcome = .saved, meanwhile: (inout AppData) -> Void = { _ in }) {
        var merged = data
        let notes = VaultSync.merge(.init(tasks: tasks, routine: routine), into: &merged, now: now, calendar: calendar)
        if outcome == .notSaved { return }
        (tasks, routine) = (notes.tasks, notes.routine)
        if outcome == .closedBeforeSaving { return }
        let before = data
        meanwhile(&data)
        if data == before {
            data = merged
        } else {
            data.takeVaultLines(from: merged)
            sync()
        }
    }

    mutating func edit(_ old: String, _ new: String) {
        #expect(tasks?.contains(old) == true, "\(old) is not in the note:\n\(tasks ?? "")")
        tasks = tasks?.replacingOccurrences(of: old, with: new)
    }

    func line(_ part: String) -> String? { tasks?.components(separatedBy: "\n").first { $0.contains(part) } }
    func todo(_ title: String) -> TodoItem? { data.todos.first { $0.title == title } }
}

@Suite struct CommentSignTests {
    /// "%%" starts a comment in Obsidian. In a name it once hid every line after it, and Dawnline added those again at each sync.
    @Test func commentSignsInNamesHideNothing() {
        let folder = TodoFolder(name: "50%% off")
        var inside = TodoItem(title: "Buy %% shoes")
        inside.folderID = folder.id
        var data = AppData(todos: [TodoItem(title: "%%"), TodoItem(title: "After"), inside])
        data.folders = [folder]
        data.lists = [TodoList(name: "List %%", entries: [ListEntry(title: "%% one"), ListEntry(title: "Two")])]
        var bench = Bench(data)
        for _ in 0..<3 { bench.sync() }
        #expect(bench.data.todos.map(\.title) == ["%%", "After", "Buy %% shoes"])
        #expect(bench.data.folders.map(\.name) == ["50%% off"] && bench.data.todos[2].folderID == folder.id)
        #expect(bench.data.lists.map(\.name) == ["List %%"] && bench.data.lists[0].entries.map(\.title) == ["%% one", "Two"])
        bench.edit("- [ ] After", "- [x] After")
        bench.sync()
        #expect(bench.todo("After")?.isDone == true)
    }

    @Test func commentSignsInNotesHideNothing() {
        let notes = ["Code: 20%% off\nUntil Friday", "Seen %% by nobody %% here"]
        var bench = Bench(AppData(todos: [TodoItem(title: "Shoes", notes: notes[0]), TodoItem(title: "Socks", notes: notes[1]), TodoItem(title: "After")]))
        for _ in 0..<3 { bench.sync() }
        #expect(bench.data.todos.map(\.notes) == notes + [""])
        let file = bench.tasks ?? ""
        #expect(file.contains("20%\\% off") && file.contains("Seen %% by nobody %% here"))
    }
}

@Suite struct VaultNoteTests {
    @Test(arguments: [
        "", "\n", "Just text", "- [ ] One\n- [x] Two  \n", "# A\r\n\r\n- [ ] Windows\r\n", "---\ntags: [a]\n---\n- [ ] x ^abc\n",
        "- [ ] a\n\n    note\n\n\n    more\n\ntext", "```\n- [ ] code\n```\n- [ ] real", "* * *\n1. first\n2) second", "%%\n- [ ] hidden\n%%\n", "- [ ] tab\n\t- [ ] child\n"
    ])
    func readingAndWritingChangesNothing(text: String) { #expect(VaultNote(text).text == text) }

    @Test func readsTheTasksPlugin() throws {
        let line = try #require(TaskLine("- [ ] Call the dentist #health ⏰ 14:30 🆔 a1 🛫 2026-12-01 ⏫ 🔁 every week 📅 2026-12-23"))
        #expect(line.title == "Call the dentist #health")
        #expect(line.date == "2026-12-23")
        #expect(line.time == "14:30")
        #expect(line.priority == .high)
        #expect(line.repeats == .weekly)
        #expect(line.head == "- [ ] Call the dentist #health ⏰ 14:30 🆔 a1 🛫 2026-12-01 ⏫ 🔁 every week 📅 2026-12-23")
        let tagged = try #require(TaskLine("* [x] Pay 📅2026-12-23 ✅ 2026-12-22 #money"))
        #expect(tagged.isDone)
        #expect(tagged.title == "Pay #money")
        #expect(tagged.doneDate == "2026-12-22")
    }

    @Test func thingsThatOnlyLookLikeDetailsStayInTheName() throws {
        #expect(try #require(TaskLine("- [ ] Buy a 📅 for 2027")).title == "Buy a 📅 for 2027")
        #expect(try #require(TaskLine("- [ ] Party 📅 2026-02-31")).title == "Party 📅 2026-02-31")
        #expect(try #require(TaskLine("- [ ] Tea ⏰ 16:00")).title == "Tea ⏰ 16:00")
        #expect(TaskLine("- [ ] ") == nil)
        #expect(TaskLine("- [link](x)") == nil)
        #expect(RoutineLine("- Call (mom)")?.name == "Call (mom)")
    }

    @Test(arguments: [
        ("- Stretch (5 min)", 5, TaskKind.timed, RoutineTask.everyDay), ("- Drink water (2 min, 500 ml, 4 bottles)", 2, .water(bottleML: 500, goal: 4), RoutineTask.everyDay),
        ("- Shower (10 min, weekdays)", 10, .timed, Set(2...6)), ("- Run (30 min, Tue Sun)", 30, .timed, Set([1, 3])), ("- [ ] Nap (20 min, weekends)", 20, .timed, Set([1, 7]))
    ])
    func readsRoutineTasks(text: String, minutes: Int, kind: TaskKind, days: Set<Int>) throws {
        let line = try #require(RoutineLine(text))
        #expect(line.length == minutes * 60)
        #expect(line.kind == kind)
        #expect(line.weekdays == days)
        #expect(line.head == text)
    }
}

@Suite struct VaultTasksTests {
    @Test func aFirstSyncWritesEverythingReadably() throws {
        var data = AppData(todos: [
            TodoItem(title: "Call the dentist", notes: "Ask about Friday\n\nBring card", due: date(12, 23, 14, 30), hasTime: true, reminds: true, repeats: .weekly, priority: .high),
            TodoItem(title: "Send the invoice")
        ], lists: [TodoList(name: "Groceries", entries: [ListEntry(title: "Eggs"), ListEntry(title: "Milk", isDone: true)])])
        data.folders = [TodoFolder(name: "Work")]
        data.todos[1].folderID = data.folders[0].id
        var old = TodoItem(title: "Long done")
        old.setDone(true, at: date(1, 1))
        data.todos.append(old)
        var bench = Bench(data)
        bench.sync()
        let text = try #require(bench.tasks).replacing(#/ \^dl-[0-9a-f]{6}/#, with: "")
        #expect(text.hasPrefix("# Tasks\n\n%%"))
        #expect(text.hasSuffix("""
        %%

        - [ ] Call the dentist ⏰ 14:30 ⏫ 🔁 every week 📅 2026-12-23
        \tAsk about Friday

        \tBring card
        - Groceries
        \t- [ ] Eggs
        \t- [x] Milk

        ## Work

        - [ ] Send the invoice

        """), "\(text)")
        #expect(bench.data.todos.count == 3, "nothing changes in Dawnline")
        #expect(bench.data.bin.isEmpty)
    }

    @Test func takesOverWhatIsWrittenInObsidian() throws {
        var bench = Bench(tasks: """
        # My tasks

        Some words of my own.

        - [ ] Clean my clothes ⏰ 08:00 📅 2026-12-24
        - an ordinary point

        ## Groceries
        - [ ] Buy milk
            - [ ] oat
        - Bakery
            - [ ] Bread
            - [x] Rolls
        """)
        let before = try #require(bench.tasks)
        bench.sync()
        let clothes = try #require(bench.todo("Clean my clothes"))
        #expect(clothes.symbol == "washer.fill")
        #expect(clothes.due == date(12, 24, 8))
        #expect(clothes.reminds, "a time in the note asks for a reminder")
        #expect(bench.data.folders.map(\.name) == ["Groceries"])
        #expect(bench.data.folders[0].symbol == "cart.fill")
        #expect(bench.todo("Buy milk")?.folderID == bench.data.folders[0].id)
        #expect(bench.todo("Buy milk")?.notes == "- [ ] oat")
        #expect(bench.data.lists.map(\.name) == ["Bakery"])
        #expect(bench.data.lists[0].entries.map(\.isDone) == [false, true])
        #expect(bench.data.todos.count == 2)
        #expect(bench.tasks?.replacing(#/ \^dl-[0-9a-f]{6}/#, with: "") == before, "only the codes were added")
    }

    @Test func tickingWorksBothWays() throws {
        var bench = Bench(tasks: "- [ ] One ^a\n- [ ] Two ^b\n")
        bench.sync()
        bench.edit("- [ ] One", "- [x] One")
        bench.data.todos[1].setDone(true, at: now)
        bench.sync()
        #expect(bench.todo("One")?.isDone == true)
        #expect(bench.line("Two") == "- [x] Two ✅ 2026-12-23 ^b")
        bench.data.todos[1].setDone(false, at: now)
        bench.sync()
        #expect(bench.line("Two") == "- [ ] Two ^b")
    }

    @Test func changesOnBothSidesOfOneTaskAreBothKept() throws {
        var bench = Bench(tasks: "- [ ] Report ^a\n")
        bench.sync()
        bench.edit("- [ ] Report", "- [ ] Yearly report")
        bench.data.todos[0].priority = .medium
        bench.data.todos[0].schedule(due: date(12, 30), hasTime: false, repeats: .monthly)
        bench.data.todos[0].notes = "Two pages"
        bench.sync()
        #expect(bench.tasks == "- [ ] Yearly report 🔼 🔁 every month 📅 2026-12-30 ^a\n\tTwo pages\n")
        #expect(bench.todo("Yearly report")?.priority == .medium)
    }

    @Test func detailsDawnlineDoesNotKnowSurvive() {
        var bench = Bench(tasks: "- [/] Rent 🛫 2026-12-01 🔺 🔁 every 2 weeks on Friday 📅 2026-12-25 #home ^mine\n")
        bench.sync()
        #expect(bench.data.todos[0].title == "Rent #home")
        bench.data.todos[0].title = "Pay rent #home"
        bench.sync()
        #expect(bench.tasks == "- [/] Pay rent #home 🛫 2026-12-01 🔺 🔁 every 2 weeks on Friday 📅 2026-12-25 ^mine\n")
    }

    @Test func deletedInObsidianGoesToTheBin() {
        var bench = Bench(tasks: "- [ ] One ^a\n- [ ] Two ^b\n- List ^c\n\t- [ ] x\n")
        bench.sync()
        bench.tasks = "- [ ] Two ^b\n"
        bench.sync()
        #expect(bench.data.todos.map(\.title) == ["Two"])
        #expect(Set(bench.data.bin.map(\.title)) == ["One", "List"])
        bench.data.restore(bench.data.bin.first { $0.title == "One" }!.id)
        bench.sync()
        #expect(bench.line("One") == "- [ ] One ^a")
    }

    @Test func deletedInDawnlineLeavesTheNote() {
        var bench = Bench(tasks: "Mine\n\n- [ ] One ^a\n    a note\n- [ ] Two ^b\n\nMore\n")
        bench.sync()
        bench.data.throwAway(bench.data.todos[0].id, at: now)
        bench.sync()
        #expect(bench.tasks == "Mine\n\n- [ ] Two ^b\n\nMore\n")
        #expect(bench.data.bin.count == 1)
    }

    @Test func aChangeCountsMoreThanADeletion() {
        var bench = Bench(tasks: "- [ ] One ^a\n- [ ] Two ^b\n")
        bench.sync()
        bench.data.throwAway(bench.data.todos[0].id, at: now)
        bench.edit("One", "One, but better")
        bench.data.todos[0].title = "Two, but better"
        bench.edit("- [ ] Two ^b\n", "")
        bench.sync()
        #expect(Set(bench.data.todos.map(\.title)) == ["One, but better", "Two, but better"])
        #expect(bench.data.bin.isEmpty)
        #expect(bench.line("Two, but better") != nil)
    }

    @Test(arguments: [nil, "", "\n  \n"]) func aLostNoteIsWrittenAgain(file: String?) {
        var bench = Bench(AppData(tasks: RoutinePreset.all[1].makeTasks(), todos: [TodoItem(title: "One"), TodoItem(title: "Two")]))
        bench.sync()
        bench.tasks = file
        bench.routine = file
        bench.sync()
        #expect(bench.data.todos.count == 2)
        #expect(bench.data.tasks.count == 5)
        #expect(bench.data.bin.isEmpty)
        #expect(bench.line("One") != nil)
        #expect(bench.routine?.contains("Breakfast (12 min)") == true)
    }

    @Test func movingBetweenFoldersWorksBothWays() {
        var bench = Bench(tasks: "- [ ] One ^a\n\n## Work\n\n- [ ] Two ^b\n\n## Home\n\n- [ ] Three ^c\n")
        bench.sync()
        let home = bench.data.folders.first { $0.name == "Home" }!.id
        bench.data.todos[bench.data.todos.firstIndex { $0.title == "One" }!].folderID = home
        bench.edit("- [ ] Two ^b\n\n## Home\n", "## Home\n\n- [ ] Two ^b\n")
        bench.sync()
        #expect(bench.tasks == "\n## Work\n\n## Home\n\n- [ ] Two ^b\n\n- [ ] Three ^c\n- [ ] One ^a\n")
        #expect(bench.data.todos.allSatisfy { $0.folderID == home })
    }

    @Test func renamingAFolderIsOneChange() {
        var bench = Bench(tasks: "## Work\n\n- [ ] One ^a\n- [ ] Two ^b\n\n## Home\n\n- [ ] Three ^c\n")
        bench.sync()
        let ids = bench.data.folders.map(\.id)
        bench.edit("## Work", "## School")
        bench.data.folders[1].name = "House"
        bench.sync()
        #expect(bench.data.folders.map(\.name) == ["School", "House"])
        #expect(bench.data.folders.map(\.id) == ids)
        #expect(bench.data.folders[0].symbol == "graduationcap.fill")
        #expect(bench.tasks == "## School\n\n- [ ] One ^a\n- [ ] Two ^b\n\n## House\n\n- [ ] Three ^c\n")
    }

    @Test func removingAFolderKeepsWordsUnderItsHeading() {
        var bench = Bench(tasks: "## Work\n\n- [ ] One ^a\n\n## Home\n\nMy own words\n\n- [ ] Two ^b\n")
        bench.sync()
        for folder in bench.data.folders { bench.data.removeFolder(folder.id, throwingAwayContents: false, at: now) }
        bench.sync()
        #expect(bench.tasks?.contains("## Work") == false)
        #expect(bench.tasks?.contains("## Home\n\nMy own words") == true)
        #expect(bench.data.folders.isEmpty)
        bench.sync()
        #expect(bench.data.folders.isEmpty)
        #expect(bench.data.todos.count == 2)
    }

    @Test func listItemsMergeOneByOne() {
        var bench = Bench(tasks: "- Shop ^a\n    - [ ] Eggs\n    - [ ] Milk\n    - [ ] Bread\n    see the flyer\n")
        bench.sync()
        #expect(bench.data.lists[0].entries.count == 3)
        bench.data.lists[0].entries[0].isDone = true
        bench.data.lists[0].entries.remove(at: 1)
        bench.data.lists[0].entries.append(ListEntry(title: "Tea"))
        bench.edit("    - [ ] Bread\n", "    - [x] Bread\n    - [ ] Jam\n")
        bench.sync()
        #expect(bench.tasks == "- Shop ^a\n    - [x] Eggs\n    - [x] Bread\n    - [ ] Jam\n    see the flyer\n    - [ ] Tea\n")
        #expect(Set(bench.data.lists[0].entries.map(\.title)) == ["Eggs", "Bread", "Tea", "Jam"])
        let settled = bench.data
        bench.sync()
        #expect(bench.data == settled)
    }

    /// The Tasks plugin puts the next one above and leaves the ticked one.
    @Test func aRepeatTickedInObsidianDoesNotComeBackTwice() {
        var bench = Bench(tasks: "- [ ] Plants 🔁 every day 📅 2026-12-22 ^a\n")
        bench.sync()
        bench.tasks = "- [ ] Plants 🔁 every day 📅 2026-12-23\n- [x] Plants 🔁 every day 📅 2026-12-22 ✅ 2026-12-22 ^a\n"
        bench.sync()
        bench.data.refresh(now: calendar.date(byAdding: .day, value: 3, to: now)!, calendar: calendar)
        bench.sync()
        #expect(bench.data.todos.filter { !$0.isDone }.count == 1)
        #expect(bench.data.todos.count == 2)
        #expect(bench.tasks?.components(separatedBy: "Plants").count == 3)
    }

    @Test func aRepeatTickedInDawnlineMovesOn() {
        var bench = Bench(tasks: "- [ ] Plants 🔁 every day 📅 2026-12-22 ^a\n")
        bench.sync()
        bench.data.todos[0].setDone(true, at: date(12, 22, 10))
        bench.sync()
        #expect(bench.tasks == "- [x] Plants 🔁 every day 📅 2026-12-22 ✅ 2026-12-22 ^a\n")
        bench.data.refresh(now: now, calendar: calendar)
        bench.sync()
        #expect(bench.tasks == "- [ ] Plants 🔁 every day 📅 2026-12-23 ^a\n")
    }

    @Test func aCopiedLineBecomesItsOwnTask() {
        var bench = Bench(tasks: "- [ ] One ^a\n- [ ] One again ^a\n")
        bench.sync()
        #expect(bench.data.todos.map(\.title) == ["One", "One again"])
        #expect(Set(bench.data.todos.map(\.vaultID)).count == 2)
        #expect(VaultNote(bench.tasks ?? "").ids.count == 2)
    }

    @Test func connectingAgainMakesNoCopies() {
        var bench = Bench(AppData(tasks: RoutinePreset.all[1].makeTasks(), todos: [TodoItem(title: "One"), TodoItem(title: "Two", due: date(12, 24))], lists: [TodoList(name: "L")]))
        bench.sync()
        var again = Bench(bench.data, tasks: bench.tasks, routine: bench.routine)
        again.sync()
        again.data.vault = bench.data.vault
        #expect(again.data == bench.data)
        #expect(again.tasks == bench.tasks)

        // The same on a new phone that was filled in by hand, without any codes.
        var fresh = Bench(AppData(tasks: RoutinePreset.all[1].makeTasks(), todos: [TodoItem(title: "One")]), tasks: bench.tasks, routine: bench.routine)
        fresh.sync()
        #expect(fresh.data.todos.count == 2)
        #expect(fresh.data.tasks.count == 5)
    }

    /// iCloud keeps both when the phone and the computer changed the note without a connection.
    @Test(arguments: [true, false]) func twoVersionsOfANoteAreBothUsed(oursWon: Bool) {
        var bench = Bench(tasks: "Words\n\n- [ ] One ^a\n- [ ] Two ^b\n", routine: "- Stretch (5 min) ^r\n")
        bench.sync()
        let start = bench.tasks!, startRoutine = bench.routine!
        bench.data.todos.append(TodoItem(title: "From the phone"))
        bench.data.todos[1].priority = .high
        bench.data.tasks[0].minutes = 9
        bench.sync()
        let theirs = start.replacingOccurrences(of: "- [ ] One", with: "- [x] One") + "- [ ] From the computer\n", theirRoutine = startRoutine + "- Tea (4 min)\n"
        var notes = oursWon ? VaultSync.Notes(tasks: bench.tasks, routine: bench.routine) : .init(tasks: theirs, routine: theirRoutine)
        notes.otherTasks = [oursWon ? theirs : bench.tasks!]
        notes.otherRoutines = [oursWon ? theirRoutine : bench.routine!]
        let saved = VaultSync.merge(notes, into: &bench.data, now: now, calendar: calendar)
        #expect(Set(bench.data.todos.map(\.title)) == ["One", "Two", "From the phone", "From the computer"])
        #expect(bench.data.todos.count == 4)
        #expect(bench.data.bin.isEmpty)
        #expect(bench.todo("One")?.isDone == true)
        #expect(Set(bench.data.tasks.map(\.name)) == ["Stretch", "Tea"])
        for title in ["Words", "One", "Two", "From the phone", "From the computer"] { #expect(saved.tasks?.components(separatedBy: title).count == 2, "\(title)") }
        #expect(saved.routine?.contains("Tea (4 min)") == true)
    }

    @Test func aBigNoteIsQuick() {
        var bench = Bench(AppData(todos: (0..<1500).map { TodoItem(title: "Task \($0)", notes: "Some words") }))
        bench.sync()
        bench.edit("Task 700 ", "Task seven hundred ")
        let took = ContinuousClock().measure { bench.sync() }
        print("1500 tasks took \(took)")
        #expect(took < .seconds(3))
        #expect(bench.todo("Task seven hundred") != nil)
    }

    @Test func remindersFromAppleStayOut() {
        var data = AppData()
        data.merge([RemoteReminder(id: "x", listName: "Home", title: "Lamp")])
        var bench = Bench(data)
        bench.sync()
        #expect(bench.tasks?.contains("Lamp") == false)
        #expect(bench.data.todos.count == 1)
    }
}

@Suite struct VaultRoutineTests {
    private func bench() -> Bench {
        var bench = Bench(AppData(tasks: RoutinePreset.all[1].makeTasks()))
        bench.sync()
        return bench
    }

    @Test func theRoutineIsWrittenReadably() {
        let text = bench().routine?.replacing(#/ \^dl-[0-9a-f]{6}/#, with: "")
        #expect(text?.hasSuffix("%%\n\n- Drink water (2 min, 500 ml, 4 bottles)\n- Stretch (5 min)\n- Shower (10 min)\n- Get dressed (5 min)\n- Breakfast (12 min)\n") == true, "\(text ?? "")")
    }

    @Test func changesGoBothWays() {
        var bench = bench()
        bench.routine = bench.routine?.replacingOccurrences(of: "Stretch (5 min)", with: "Yoga (15 min, Mon Wed)")
        bench.data.tasks[2].minutes = 8
        bench.sync()
        #expect(bench.data.tasks[1].name == "Yoga")
        #expect(bench.data.tasks[1].minutes == 15)
        #expect(bench.data.tasks[1].weekdays == [2, 4])
        #expect(bench.routine?.contains("- Shower (8 min)") == true)
    }

    @Test func orderFollowsTheSideThatMovedSomething() {
        var bench = bench()
        bench.data.tasks.swapAt(0, 1)
        bench.sync()
        func names(_ bench: Bench) -> [String] { VaultNote(bench.routine ?? "").elements.compactMap { if case .block(let b) = $0 { RoutineLine(b.head)?.name } else { nil } } }
        #expect(names(bench) == ["Stretch", "Drink water", "Shower", "Get dressed", "Breakfast"])
        var lines = bench.routine!.components(separatedBy: "\n")
        let shower = lines.firstIndex { $0.contains("Shower") }!
        lines.insert(lines.remove(at: shower), at: shower - 2)
        lines.insert("- Read a book", at: shower + 1)
        bench.routine = lines.joined(separator: "\n")
        bench.data.tasks.append(RoutineTask(name: "Walk", symbol: "figure.walk", minutes: 9))
        bench.sync()
        #expect(bench.data.tasks.map(\.name) == ["Shower", "Stretch", "Drink water", "Read a book", "Get dressed", "Breakfast", "Walk"])
        #expect(names(bench) == bench.data.tasks.map(\.name))
        #expect(bench.data.tasks[3].symbol == "book.fill")
        #expect(bench.data.tasks[3].minutes == 5)
    }

    @Test func deletingWorksBothWays() {
        var bench = bench()
        bench.data.tasks.remove(at: 0)
        bench.routine = bench.routine?.components(separatedBy: "\n").filter { !$0.contains("Shower") }.joined(separator: "\n")
        bench.sync()
        #expect(bench.data.tasks.map(\.name) == ["Stretch", "Get dressed", "Breakfast"])
        #expect(bench.routine?.contains("Drink water") == false)
    }
}

/// Random changes on both sides, with some saves that fail, as when Obsidian writes at the same moment.
@Suite struct VaultStressTests {
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    @Test(arguments: 0..<1000) func nothingIsLostAndBothSidesAgree(seed: Int) throws {
        var dice = Dice(state: UInt64(seed))
        var count = 0
        func fresh(_ kind: String) -> String { count += 1; return "\(kind) number\(count)x" }
        var bench = Bench(tasks: seed.isMultiple(of: 2) ? nil : "My words 1\n\n- [ ] first number0x\n\n## Work\n\nMy words 2\n\n- a point\n")
        /// Everything ever written that nobody deleted.
        var alive = Set(seed.isMultiple(of: 2) ? [] : ["first number0x"])

        func change(_ data: inout AppData) {
            let i = data.todos.indices.randomElement(using: &dice)
            switch Int.random(in: 0...8, using: &dice) {
            case 0, 1:
                let title = fresh("here")
                alive.insert(title)
                var item = TodoItem(title: title, notes: Bool.random(using: &dice) ? "line\n\nline" : "", due: Bool.random(using: &dice) ? date(12, 24, 8) : nil, hasTime: true)
                item.folderID = data.folders.randomElement(using: &dice)?.id
                data.todos.append(item)
            case 2: if let i { data.todos[i].setDone(!data.todos[i].isDone, at: now) }
            case 3: if let i { data.todos[i].priority = Priority.allCases.randomElement(using: &dice)! }
            case 4: if let i { data.todos[i].folderID = data.folders.randomElement(using: &dice)?.id }
            case 5: data.folders.append(TodoFolder(name: fresh("Folder")))
            case 6: if let folder = data.folders.randomElement(using: &dice) { data.removeFolder(folder.id, throwingAwayContents: false, at: now) }
            case 7: if let i = data.folders.indices.randomElement(using: &dice) { data.folders[i].name = fresh("Renamed") }
            default:
                if let i {
                    alive.remove(data.todos[i].title)
                    data.throwAway(data.todos[i].id, at: now)
                }
            }
        }

        for _ in 0..<12 {
            for _ in 0..<Int.random(in: 0...3, using: &dice) { change(&bench.data) }
            if var lines = bench.tasks?.components(separatedBy: "\n") {
                for _ in 0..<Int.random(in: 0...3, using: &dice) {
                    let tasks = lines.indices.filter { lines[$0].hasPrefix("- [") }
                    let headings = lines.indices.filter { lines[$0].hasPrefix("## ") }
                    switch Int.random(in: 0...6, using: &dice) {
                    case 0, 1:
                        let title = fresh("there")
                        alive.insert(title)
                        lines.insert("- [ ] \(title)", at: lines.count)
                    case 2: if let i = tasks.randomElement(using: &dice) { lines[i] = lines[i].hasPrefix("- [ ]") ? "- [x]" + lines[i].dropFirst(5) : "- [ ]" + lines[i].dropFirst(5) }
                    case 3: if let i = headings.randomElement(using: &dice) { lines[i] = "## " + fresh("Heading") }
                    case 4: lines.append("## " + fresh("New"))
                    case 5:
                        // Move a task to the end, with its notes.
                        if let i = tasks.randomElement(using: &dice) {
                            let end = lines[(i + 1)...].firstIndex { !$0.isEmpty && !$0.hasPrefix("\t") } ?? lines.count
                            let moved = Array(lines[i..<end])
                            lines.removeSubrange(i..<end)
                            lines += moved
                        }
                    default: if let i = tasks.randomElement(using: &dice), let title = alive.first(where: lines[i].contains) { alive.remove(title); lines.remove(at: i) }
                    }
                }
                bench.tasks = lines.joined(separator: "\n")
            }
            switch Int.random(in: 0...5, using: &dice) {
            case 0: bench.sync(.notSaved)
            case 1:
                bench.sync(.closedBeforeSaving)
                bench.sync()
            case 2: bench.sync { change(&$0) }
            default: bench.sync()
            }
        }
        bench.sync()

        let text = try #require(bench.tasks)
        let titles = bench.data.todos.map(\.title)
        #expect(Set(titles).count == titles.count, "something was doubled: \(titles.sorted())")
        for title in alive { #expect(titles.contains(title), "\(title) was lost") }
        for item in bench.data.todos where item.vaultID != nil { #expect(text.contains(item.title), "\(item.title) is not in the note") }
        if !seed.isMultiple(of: 2) { for words in ["My words 1", "My words 2", "- a point"] { #expect(text.contains(words), "\(words) was lost") } }

        let settled = bench
        bench.sync()
        #expect(bench.data == settled.data, "a second sync changed something")
        #expect(bench.tasks == settled.tasks)
    }
}
