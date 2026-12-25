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

        let before = sections(data)
        #expect(before.upcoming.isEmpty, "it has one place, and that is in its folder")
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
        #expect(sections(data).upcoming.map(\.title) == ["Loose", "Pack"], "without any folder, all of them")
        data.folders = [personal]
        let s = sections(data)
        #expect(s.upcoming.map(\.title) == ["Loose"], "never twice")
        #expect(s.folders[0].items.map(\.title) == ["Tickets"])
        #expect(s.folders[0].upcoming.map(\.title) == ["Pack"])
    }

    @Test func allLaterTasksCanBeInOnePlace() {
        var data = AppData(todos: [item("Pack", day(2026, 12, 30), in: personal), item("Loose", day(2027, 1, 24)), item("Rent", day(2026, 12, 24), in: personal)])
        data.folders = [personal]
        #expect(data.todoView.upcomingIsInFolders)
        data.todoView.gathersUpcoming = true
        #expect(!data.todoView.upcomingIsInFolders)
        let s = sections(data)
        #expect(s.upcoming.map(\.title) == ["Rent", "Pack", "Loose"], "by day, whatever folder they are in")
        #expect(s.folders[0].upcomingCount == 2, "the folder still says how many wait")
        data.todoView.gathersUpcoming = false
        data.todoView.show(.upcoming, false)
        #expect(!data.todoView.upcomingIsInFolders, "hidden is hidden everywhere")
    }

    @Test(arguments: [false, true]) func nothingIsLostOrShownTwice(isGathered: Bool) {
        var data = AppData()
        let other = TodoFolder(name: "Trip")
        data.folders = [personal, other]
        data.todoView.gathersUpcoming = isGathered
        for (index, folder) in [nil, personal, other].enumerated() {
            for offset in -2...40 { data.todos.append(item("\(index) \(offset)", calendar.date(byAdding: .day, value: offset, to: day(2026, 12, 23)), in: folder)) }
        }
        let s = sections(data)
        let inFolders = s.folders.flatMap { $0.items + (data.todoView.upcomingIsInFolders ? $0.upcoming : []) }
        let shown = s.today + s.upcoming + s.done + inFolders
        #expect(shown.count == data.todos.count)
        #expect(Set(shown.map(\.id)) == Set(data.todos.map(\.id)))
        #expect(UpcomingGroup.make(s.upcoming, now: now, calendar: calendar).flatMap(\.items) == s.upcoming, "the groups keep everything, in order")
    }

    @Test func aRepeatingTaskWaitsForItsNextDay() {
        var gym = TodoItem(title: "Gym", due: day(2026, 12, 23), repeats: .weekly)
        gym.folderID = personal.id
        gym.setDone(true, at: now)
        var data = AppData(todos: [gym])
        data.folders = [personal]
        #expect(sections(data).folders[0].finished.count == 1, "ticked, it lies in the light for the day")
        data.look = .classic
        #expect(sections(data).folders[0].items.count == 1, "or stays where it is, with the look of before")
        data.refresh(now: day(2026, 12, 24, 8), calendar: calendar)
        #expect(sections(data, at: day(2026, 12, 24, 8)).folders[0].upcoming.map(\.title) == ["Gym"])
        #expect(sections(data, at: day(2026, 12, 30, 8)).folders[0].items.map(\.title) == ["Gym"])
    }

    @Test func groupsByDayThenWeekThenMonth() {
        // Weeks start on Sunday here, so next week is 27 December to 2 January.
        var calendar = calendar
        calendar.firstWeekday = 1
        let dates = [day(2026, 12, 24), day(2026, 12, 25), day(2026, 12, 25, 9), day(2026, 12, 29), day(2026, 12, 30), day(2027, 1, 2), day(2027, 1, 3), day(2027, 2, 1), day(2028, 2, 1)]
        let items = dates.enumerated().map { item("\($0.offset)", $0.element) }
        let groups = UpcomingGroup.make(items, now: now, calendar: calendar)
        #expect(groups.map(\.when) == [.tomorrow, .day(day(2026, 12, 25)), .day(day(2026, 12, 29)), .nextWeek, .month(day(2027, 1, 1)), .month(day(2027, 2, 1)), .month(day(2028, 2, 1))])
        #expect(groups.map(\.items.count) == [1, 2, 1, 2, 1, 1, 1])
        let early = UpcomingGroup.make([item("a", day(2026, 12, 28))], now: day(2026, 12, 2), calendar: calendar)
        #expect(early.map(\.when) == [.laterThisMonth])
    }

    @Test func namesTheNextDay() {
        let dates = [day(2026, 12, 24), day(2026, 12, 25, 9), day(2026, 12, 29, 23), day(2026, 12, 30), day(2027, 10, 22), day(2027, 10, 23), day(2028, 2, 1)]
        #expect(dates.map { UpcomingGroup.name(of: $0, now: now, calendar: calendar) } == [.tomorrow, .weekday, .weekday, .date, .date, .dateWithYear, .dateWithYear])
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
        data.todoView.gathersUpcoming = true
        let file = DataFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("dawnline-\(UUID().uuidString).json"))
        try file.save(data)
        #expect(try file.load() == data)

        // A file from before this version, and one from a later version with a section this one does not know.
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        var folders = try #require(json["folders"] as? [[String: Any]])
        folders[0]["opensUpcoming"] = nil
        json["folders"] = folders
        json["todoView"] = ["hidden": ["lists", "somethingNew"], "opensUpcoming": false]
        try JSONSerialization.data(withJSONObject: json).write(to: file.url)
        #expect(try file.load()?.todoView.hidden == [.lists])
        #expect(try file.load()?.todoView.gathersUpcoming == false)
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
}
