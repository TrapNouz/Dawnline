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
        #expect(before.upcoming.map(\.title) == ["Pay rent"])
        #expect(before.folders[0].items.isEmpty)
        #expect(before.folders[0].upcomingCount == 1)
        #expect(before.folders[0].leftCount == 0)
        #expect(!before.folders[0].isEmpty, "it still holds a task")

        // One second before midnight, then midnight.
        #expect(sections(data, at: day(2026, 12, 25).addingTimeInterval(-1)).upcoming.count == 1)
        let onTheDay = sections(data, at: day(2026, 12, 25))
        #expect(onTheDay.upcoming.isEmpty)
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

    @Test func aFolderCanKeepItsLaterTasks() {
        var data = AppData(todos: [item("Pack", day(2026, 12, 30), in: personal), item("Tickets", nil, in: personal), item("Loose", day(2026, 12, 24))])
        data.folders = [personal]
        data.folders[0].keepsUpcoming = true
        let s = sections(data)
        #expect(s.upcoming.map(\.title) == ["Loose"], "never twice")
        #expect(s.folders[0].items.map(\.title) == ["Tickets"])
        #expect(s.folders[0].upcoming.map(\.title) == ["Pack"])
    }

    @Test func nothingIsLostOrShownTwice() {
        var data = AppData()
        var other = TodoFolder(name: "Trip")
        other.keepsUpcoming = true
        data.folders = [personal, other]
        for (index, folder) in [nil, personal, other].enumerated() {
            for offset in -2...40 { data.todos.append(item("\(index) \(offset)", calendar.date(byAdding: .day, value: offset, to: day(2026, 12, 23)), in: folder)) }
        }
        let s = sections(data)
        let shown = s.today + s.upcoming + s.done + s.folders.flatMap { $0.items + ($0.folder.keepsUpcoming ? $0.upcoming : []) }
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
        #expect(sections(data).folders[0].items.count == 1, "ticked, it stays for the day")
        data.refresh(now: day(2026, 12, 24, 8), calendar: calendar)
        #expect(sections(data, at: day(2026, 12, 24, 8)).upcoming.map(\.title) == ["Gym"])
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
        data.folders[0].keepsUpcoming = true
        for part in [TodoPart.upcoming, .lists, .done] { data.todoView.show(part, false) }
        data.todoView.show(.lists, true)
        #expect(data.todoView.hidden == [.upcoming, .done])
        data.todoView.opensUpcoming = true
        let file = DataFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("dawnline-\(UUID().uuidString).json"))
        try file.save(data)
        #expect(try file.load() == data)

        // A file from before this version, and one from a later version with a section this one does not know.
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        var folders = try #require(json["folders"] as? [[String: Any]])
        folders[0]["keepsUpcoming"] = nil
        json["folders"] = folders
        json["todoView"] = ["hidden": ["lists", "somethingNew"], "opensUpcoming": false]
        try JSONSerialization.data(withJSONObject: json).write(to: file.url)
        #expect(try file.load()?.todoView.hidden == [.lists])
        #expect(try file.load()?.folders.first?.keepsUpcoming == false)
        json["todoView"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: file.url)
        #expect(try file.load()?.todoView == TodoView())
    }
}
