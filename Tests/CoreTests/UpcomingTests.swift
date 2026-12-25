import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()
private func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))! }

@Suite struct UpcomingTests {
    /// A Wednesday.
    let now = day(2026, 12, 23, 8)
    let personal = TodoFolder(name: "Personal")

    private func item(_ title: String, _ due: Date?, in folder: TodoFolder? = nil) -> TodoItem {
        var item = TodoItem(title: title, due: due)
        item.folderID = folder?.id
        return item
    }

    private func sections(_ data: AppData, at date: Date? = nil) -> TodoSections { TodoSections(data, now: date ?? now, calendar: calendar) }

    @Test func aLaterTaskWaitsInUpcomingAndComesBackOnItsDay() throws {
        var data = AppData(todos: [item("Pay rent", day(2026, 12, 25), in: personal)])
        data.folders = [personal]

        #expect(sections(data).upcoming.map(\.title) == ["Pay rent"], "all that comes later is in one place")
        #expect(sections(data).folders[0].upcomingCount == 1, "and the folder says that something waits")
        data.todoView.keepsUpcomingInFolders = true
        let before = sections(data)
        #expect(before.upcoming.isEmpty, "never twice")
        #expect(before.folders[0].upcoming.map(\.title) == ["Pay rent"])
        #expect(before.folders[0].items.isEmpty)
        #expect(before.folders[0].upcomingCount == 1)
        #expect(before.folders[0].leftCount == 0)
        #expect(!before.folders[0].isEmpty, "it still holds a task")

        // One second before midnight, then midnight.
        #expect(sections(data, at: day(2026, 12, 25).addingTimeInterval(-1)).folders[0].upcoming.count == 1)
        let onTheDay = sections(data, at: day(2026, 12, 25))
        #expect(onTheDay.folders[0].upcoming.isEmpty)
        #expect(onTheDay.folders[0].items.map(\.title) == ["Pay rent"])
        #expect(onTheDay.folders[0].dueCount == 1)

        // Not done: late, and still in its folder.
        #expect(sections(data, at: day(2026, 12, 28)).folders[0].items.count == 1)
        #expect(data.todos[0].folderID == personal.id, "it never left its folder")
    }

    @Test func tasksWithoutADateStayInTheirFolder() {
        var data = AppData(todos: [item("Someday", nil, in: personal)])
        data.folders = [personal]
        #expect(sections(data).folders[0].items.count == 1)
        #expect(sections(data).upcoming.isEmpty)
    }

    @Test func laterTasksWithoutAFolderWaitOnThePage() {
        var data = AppData(todos: [item("Pack", day(2026, 12, 30), in: personal), item("Tickets", nil, in: personal), item("Loose", day(2026, 12, 24))])
        data.todoView.keepsUpcomingInFolders = true
        #expect(sections(data).upcoming.map(\.title) == ["Loose", "Pack"], "without any folder, all of them")
        data.folders = [personal]
        let s = sections(data)
        #expect(s.upcoming.map(\.title) == ["Loose"], "never twice")
        #expect(s.folders[0].items.map(\.title) == ["Tickets"])
        #expect(s.folders[0].upcoming.map(\.title) == ["Pack"])
    }

    @Test func allLaterTasksAreInOnePlace() {
        var data = AppData(todos: [item("Pack", day(2026, 12, 30), in: personal), item("Loose", day(2027, 1, 24)), item("Rent", day(2026, 12, 24), in: personal)])
        data.folders = [personal]
        #expect(!data.todoView.upcomingIsInFolders)
        let s = sections(data)
        #expect(s.upcoming.map(\.title) == ["Rent", "Pack", "Loose"], "by day, whatever folder they are in")
        #expect(s.folders[0].upcomingCount == 2, "the folder still says how many wait")
        data.todoView.keepsUpcomingInFolders = true
        #expect(data.todoView.upcomingIsInFolders)
        data.todoView.show(.upcoming, false)
        #expect(!data.todoView.upcomingIsInFolders, "hidden is hidden everywhere")
    }

    @Test(arguments: [false, true]) func nothingIsLostOrShownTwice(inFolders: Bool) {
        var data = AppData()
        let other = TodoFolder(name: "Trip")
        data.folders = [personal, other]
        data.todoView.keepsUpcomingInFolders = inFolders
        for (index, folder) in [nil, personal, other].enumerated() {
            for offset in -2...40 { data.todos.append(item("\(index) \(offset)", calendar.date(byAdding: .day, value: offset, to: day(2026, 12, 23)), in: folder)) }
        }
        let s = sections(data)
        let inFolders = s.folders.flatMap { $0.items + (data.todoView.upcomingIsInFolders ? $0.upcoming : []) }
        let shown = s.today + s.upcoming + s.done + inFolders
        #expect(shown.count == data.todos.count)
        #expect(Set(shown.map(\.id)) == Set(data.todos.map(\.id)))
        #expect(UpcomingDay.make(s.upcoming, calendar: calendar).flatMap(\.items) == s.upcoming, "the days keep everything, in order")
    }

    @Test func aRepeatingTaskWaitsForItsNextDay() {
        var gym = TodoItem(title: "Gym", due: day(2026, 12, 23), repeats: .weekly)
        gym.folderID = personal.id
        gym.setDone(true, at: now)
        var data = AppData(todos: [gym])
        data.folders = [personal]
        data.todoView.keepsUpcomingInFolders = true
        #expect(sections(data).folders[0].finished.count == 1, "ticked, it lies in the light for the day")
        data.look = .classic
        #expect(sections(data).folders[0].items.count == 1, "or stays where it is, with the look of before")
        data.refresh(now: day(2026, 12, 24, 8), calendar: calendar)
        #expect(sections(data, at: day(2026, 12, 24, 8)).folders[0].upcoming.map(\.title) == ["Gym"])
        #expect(sections(data, at: day(2026, 12, 30, 8)).folders[0].items.map(\.title) == ["Gym"])
    }

    @Test func everyDayStandsOnItsOwn() {
        let dates = [day(2026, 12, 24), day(2026, 12, 25), day(2026, 12, 25, 9), day(2026, 12, 25, 23), day(2027, 2, 1), day(2028, 2, 1)]
        let days = UpcomingDay.make(dates.enumerated().map { item("\($0.offset)", $0.element) } + [item("Someday", nil)], calendar: calendar)
        #expect(days.map(\.day) == [day(2026, 12, 24), day(2026, 12, 25), day(2027, 2, 1), day(2028, 2, 1)])
        #expect(days.map { $0.items.map(\.title) } == [["0"], ["1", "2", "3"], ["4"], ["5"]])
        #expect(Set(days.map(\.id)).count == days.count)
    }

    @Test func namesTheNextDay() {
        let dates = [day(2026, 12, 24), day(2026, 12, 25, 9), day(2026, 12, 29, 23), day(2026, 12, 30), day(2027, 10, 22), day(2027, 10, 23), day(2028, 2, 1)]
        #expect(dates.map { UpcomingDay.name(of: $0, now: now, calendar: calendar) } == [.tomorrow, .weekday, .weekday, .date, .date, .dateWithYear, .dateWithYear])
    }

    @Test func removingAFolderTakesItsLaterTasksAlong() {
        var data = AppData(todos: [item("Later", day(2027, 1, 5), in: personal)])
        data.folders = [personal]
        var emptied = data
        emptied.removeFolder(personal.id, throwingAwayContents: true, at: now)
        #expect(emptied.bin.map(\.title) == ["Later"])
        data.removeFolder(personal.id, throwingAwayContents: false, at: now)
        #expect(sections(data).upcoming.map(\.title) == ["Later"])
    }

    @Test func choicesAreSavedAndOldFilesStillOpen() throws {
        var data = AppData()
        data.folders = [personal]
        data.folders[0].opensUpcoming = true
        for part in [TodoPart.upcoming, .lists, .done] { data.todoView.show(part, false) }
        data.todoView.show(.lists, true)
        #expect(data.todoView.hidden == [.upcoming, .done])
        data.todoView.opensUpcoming = true
        data.todoView.keepsUpcomingInFolders = true
        let file = DataFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("dawnline-\(UUID().uuidString).json"))
        try file.save(data)
        #expect(try file.load() == data)

        // A file from before this version, and one from a later version with a section this one does not know.
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        var folders = try #require(json["folders"] as? [[String: Any]])
        folders[0]["opensUpcoming"] = nil
        json["folders"] = folders
        json["todoView"] = ["hidden": ["lists", "somethingNew"], "opensUpcoming": false, "gathersUpcoming": false]
        try JSONSerialization.data(withJSONObject: json).write(to: file.url)
        #expect(try file.load()?.todoView.hidden == [.lists])
        #expect(try file.load()?.todoView.keepsUpcomingInFolders == false, "nobody chose that, it was only how it used to be")
        #expect(try file.load()?.folders.first?.opensUpcoming == false)
        // Until 1.6.0 a folder could be set to show its later tasks all the time. Those stay in sight.
        folders[0]["keepsUpcoming"] = true
        json["folders"] = folders
        try JSONSerialization.data(withJSONObject: json).write(to: file.url)
        #expect(try file.load()?.folders.first?.opensUpcoming == true)
        json["todoView"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: file.url)
        #expect(try file.load()?.todoView == TodoView())
    }

    @Test func aListRemembersWhetherItIsOpen() throws {
        var list = TodoList(name: "Groceries", entries: [ListEntry(title: "Eggs")])
        #expect(list.isOpen, "a new one shows what is in it")
        list.isOpen = false
        #expect(try JSONDecoder().decode(TodoList.self, from: JSONEncoder().encode(list)) == list)
        var old = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(list)) as? [String: Any])
        old["isOpen"] = nil
        #expect(try JSONDecoder().decode(TodoList.self, from: JSONSerialization.data(withJSONObject: old)).isOpen, "one from an earlier version stays as it was seen")
    }
}
