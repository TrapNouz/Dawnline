import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()
private let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9))!

@Suite struct FolderTests {
    private let work = TodoFolder(name: "Work")
    private let home = TodoFolder(name: "Home")

    private func item(_ title: String, in folder: TodoFolder?, due: Date? = nil) -> TodoItem {
        var item = TodoItem(title: title, due: due)
        item.folderID = folder?.id
        return item
    }

    private func data() -> AppData {
        var groceries = TodoList(name: "Groceries", entries: [ListEntry(title: "Eggs"), ListEntry(title: "Milk", isDone: true)])
        groceries.folderID = home.id
        var data = AppData(todos: [
            item("Report", in: work), item("Late invoice", in: work, due: calendar.date(byAdding: .day, value: -1, to: now)),
            item("Next week", in: work, due: calendar.date(byAdding: .day, value: 7, to: now)), item("Loose", in: nil)
        ], lists: [groceries, TodoList(name: "Packing")])
        data.folders = [work, home]
        return data
    }

    @Test(arguments: [
        ("Work", "briefcase.fill"), ("School", "graduationcap.fill"), ("Home", "house.fill"), ("Groceries", "cart.fill"), ("Shopping", "cart.fill"),
        ("Family", "figure.2.and.child.holdinghands"), ("Health", "heart.fill"), ("Fitness", "dumbbell.fill"), ("Travel", "suitcase.fill"),
        ("Money", "banknote.fill"), ("Bills", "banknote.fill"), ("Personal", "person.fill"), ("Ideas", "lightbulb.fill"), ("Car", "car.fill"),
        ("Garden", "leaf.fill"), ("Wedding", "heart.fill"), ("Someday", "hourglass"), ("Hobbies", "paintpalette.fill"), ("Pets", "pawprint.fill"),
        ("Goals", "trophy.fill"), ("Christmas", "gift.fill"), ("Cleaning", "bubbles.and.sparkles.fill"), ("Reminders", "bell.fill"), ("Music", "music.note")
    ])
    func iconMatchesTheFolderName(name: String, symbol: String) {
        #expect(IconCatalog.match(name) == symbol)
    }

    @Test func aFolderHoldsItsThingsLikeASection() throws {
        let data = data()
        let sections = TodoSections(data, now: now, calendar: calendar)
        #expect(sections.today.map(\.title) == ["Loose"])
        #expect(sections.upcoming.map(\.title) == ["Next week"], "what comes later is in one place, whatever folder it is in")
        #expect(sections.lists.map(\.name) == ["Packing"])
        #expect(sections.folders.map(\.folder.name) == ["Work", "Home"])
        let first = try #require(sections.folders.first)
        #expect(first.items.map(\.title) == ["Late invoice", "Report"])
        #expect(first.leftCount == 2)
        #expect(first.upcoming.map(\.title) == ["Next week"])
        #expect(first.dueCount == 1)
        #expect(sections.folders[1].lists.map(\.name) == ["Groceries"])
        #expect(sections.folders[1].leftCount == 1)
    }

    @Test func anEmptyFolderStillShows() {
        var data = AppData()
        data.folders = [work]
        #expect(TodoSections(data, now: now, calendar: calendar).folders.map(\.isEmpty) == [true])
    }

    @Test func somethingInAMissingFolderIsNotLost() {
        var data = data()
        data.folders = []
        let sections = TodoSections(data, now: now, calendar: calendar)
        #expect(sections.today.count + sections.upcoming.count == 4)
        #expect(sections.lists.count == 2)
    }

    @Test func somethingCanBeMovedToAnotherFolderAndOutOfAll() throws {
        var data = data()
        let loose = try #require(data.todos.last), packing = try #require(data.lists.last)
        data.move(loose.id, to: home.id)
        data.move(packing.id, to: work.id)
        #expect(data.todos.last?.folderID == home.id && data.lists.last?.folderID == work.id)
        #expect(data.todos.dropLast().allSatisfy { $0.folderID == work.id }, "nothing else moves")
        data.move(loose.id, to: UUID())
        #expect(data.todos.last?.folderID == home.id, "it never goes to a folder that isn't there")
        data.move(loose.id, to: nil)
        #expect(TodoSections(data, now: now, calendar: calendar).today.map(\.title) == ["Loose"])
    }

    @Test func tagsSayWhereSomethingBelongs() throws {
        var data = data()
        #expect(data.showsTag(of: work.id) && data.showsTag(of: nil), "also that it is in none")
        data.todoView.showsTags = false
        #expect(!data.showsTag(of: work.id) && !data.showsTag(of: nil))
        #expect(data.showsTag(of: work.id, isAway: true), "outside of its folder it still says so")
        #expect(!data.showsTag(of: nil, isAway: true) && !data.showsTag(of: UUID(), isAway: true))
        data.todoView.showsTags = true
        data.folders = []
        #expect(!data.showsTag(of: nil), "without folders there is nothing to tell apart")
        // Data of an older version has no such choice yet.
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(data.todoView)) as? [String: Any])
        old["showsTags"] = nil
        #expect(try JSONDecoder().decode(TodoView.self, from: JSONSerialization.data(withJSONObject: old)).showsTags)
    }

    @Test func removingAFolderKeepsWhatWasInIt() {
        var data = data()
        data.removeFolder(work.id, throwingAwayContents: false, at: now)
        #expect(data.folders == [home])
        #expect(data.todos.count == 4)
        #expect(data.todos.allSatisfy { $0.folderID == nil })
        #expect(data.bin.isEmpty)
    }

    @Test func removingAFolderWithItsContentsFillsTheBin() {
        var data = data()
        data.removeFolder(work.id, throwingAwayContents: true, at: now)
        #expect(data.todos.map(\.title) == ["Loose"])
        #expect(data.bin.count == 3)
        let report = data.bin.first { $0.title == "Report" }!
        data.restore(report.id)
        #expect(data.todos.last?.title == "Report")
        #expect(data.todos.last?.folderID == nil, "its folder is gone")
    }

    @Test func restoringPutsItBackInItsFolder() {
        var data = data()
        let list = data.lists[0].id
        data.throwAway(list, at: now)
        data.restore(list)
        #expect(data.lists.last?.folderID == home.id)
    }

    @Test func foldersCanBeReordered() {
        var data = data()
        data.moveFolder(home.id, by: -1)
        #expect(data.folders.map(\.name) == ["Home", "Work"])
        data.moveFolder(home.id, by: -1)
        #expect(data.folders.map(\.name) == ["Home", "Work"])
    }

    @Test func foldersAreSaved() throws {
        var data = data()
        data.folders[0].isOpen = false
        let file = DataFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("dawnline-\(UUID().uuidString).json"))
        try file.save(data)
        #expect(try file.load() == data)
    }
}

@Suite struct ReminderFolderTests {
    private func reminder(_ id: String, _ title: String, list: String) -> RemoteReminder { RemoteReminder(id: id, listName: list, title: title) }

    @Test func eachReminderListBecomesAFolder() {
        var data = AppData()
        data.folders = [TodoFolder(name: "home")]
        data.merge([reminder("a", "Lamp", list: "Home"), reminder("b", "Eggs", list: "Groceries"), reminder("c", "Milk", list: "Groceries")])
        #expect(data.folders.map(\.name) == ["home", "Groceries"])
        #expect(data.folders[1].symbol == "cart.fill")
        #expect(data.todos.map(\.folderID) == [data.folders[0].id, data.folders[1].id, data.folders[1].id])
    }

    @Test func movingItHereStaysUntilItsListChanges() {
        var data = AppData()
        let mine = TodoFolder(name: "Mine")
        data.folders = [mine]
        data.merge([reminder("a", "Lamp", list: "Home")])
        data.todos[0].folderID = mine.id
        data.merge([reminder("a", "Lamp", list: "Home")])
        #expect(data.todos[0].folderID == mine.id)
        #expect(data.folders == [mine], "the empty folder for Home goes away")
        data.merge([reminder("a", "Lamp", list: "Work")])
        #expect(data.folders.map(\.name) == ["Mine", "Work"])
        #expect(data.todos[0].folderID == data.folders[1].id)
    }

    @Test func turningRemindersOffTakesItsFoldersAway() {
        var data = AppData()
        data.folders = [TodoFolder(name: "Mine")]
        data.reminders.isOn = true
        data.merge([reminder("a", "Lamp", list: "Home")])
        data.disconnectReminders()
        #expect(data.folders.map(\.name) == ["Mine"])
    }

    @Test func onlyRealChangesAreSentToReminders() {
        var before = AppData(todos: [TodoItem(title: "Own")])
        before.reminders.isOn = true
        before.merge([reminder("a", "Lamp", list: "Home"), reminder("b", "Rug", list: "Home")])
        var after = before
        after.todos[0].title = "Own, changed"
        after.todos[1].symbol = "star.fill"
        after.todos[1].tint = .pink
        after.todos[1].folderID = nil
        #expect(after.reminderChanges(since: before).isEmpty)

        after.todos[1].setDone(true, at: now)
        after.throwAway(after.todos[2].id, at: now)
        #expect(after.reminderChanges(since: before) == [.update(old: before.todos[1], new: after.todos[1]), .delete(id: "b")])

        after.disconnectReminders()
        #expect(after.reminderChanges(since: before).isEmpty, "turning it off must not delete anything in Reminders")
    }
}

@Suite struct UnfoldingTests {
    /// The page shows 600 points of itself.
    private func scroll(_ top: Double, _ bottom: Double, from now: Double = 0) -> Double? { Unfolding.scroll(top: top, bottom: bottom, from: now, visible: 600) }

    @Test func whatFitsStaysWhereItIs() {
        #expect(scroll(100, 300) == nil)
        #expect(scroll(400, 580) == nil)
        #expect(scroll(700, 900, from: 500) == nil)
    }

    @Test func theEndComesIntoView() {
        #expect(scroll(500, 700) == 120)
        #expect(scroll(1000, 1200, from: 500) == 620)
    }

    @Test func aLongOneStopsWithItsTitleInTheUpperThird() {
        #expect(scroll(500, 3000) == 320)
        #expect(scroll(500, 3000, from: 320) == nil)
    }

    @Test func thePageNeverMovesDown() {
        #expect(scroll(500, 3000, from: 600) == nil)
        #expect(scroll(5, 3000) == nil)
    }
}
