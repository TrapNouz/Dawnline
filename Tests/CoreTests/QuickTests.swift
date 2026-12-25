import Foundation
import Testing
@testable import DawnlineCore

@Suite struct QuickTests {
    let now = Date(timeIntervalSince1970: 1_798_000_000)
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Toronto")!
        return c
    }
    private func later(_ minutes: Double) -> Date { now.addingTimeInterval(minutes * 60) }

    @Test func oneTapIsEnough() {
        let plain = QuickTask(minutes: 5, now: now)
        #expect(plain.name == "5 min timer")
        #expect(plain.symbol == "timer")
        #expect(plain.end == later(5))
        #expect(plain.rings(after: now) == [later(5)])
        #expect(QuickTask(name: "  Call Mia  ", minutes: 5, now: now).name == "Call Mia")
        #expect(QuickTask(name: " \n ", minutes: 90, now: now).name == "1 h 30 min timer")
    }

    @Test(arguments: [("Take out the laundry", "washer.fill"), ("Call Mia back", "phone.fill"), ("Check the oven", "oven.fill"), ("Tea", "mug.fill"), ("Xyzzy", "timer")])
    func itsIconFollowsTheWords(name: String, symbol: String) {
        #expect(QuickTask(name: name, minutes: 5, now: now).symbol == symbol)
    }

    @Test func itSinksAndIsGone() {
        let task = QuickTask(name: "Tea", minutes: 4, now: now)
        #expect([0, 1, 2, 3, 4, 9].map { task.part(at: later($0)) } == [1, 0.75, 0.5, 0.25, 0, 0])
        #expect(task.part(at: later(-3)) == 1, "a clock that was set back must not lift it out of the picture")
        var data = AppData()
        data.save(task)
        #expect(data.quickTasks(at: later(3.9)).count == 1)
        #expect(data.quickTasks(at: later(4).addingTimeInterval(9)).count == 1, "a moment to say goodbye")
        #expect(data.quickTasks(at: later(4).addingTimeInterval(10)).isEmpty, "then it is gone")
        #expect(data.nextQuick(at: later(4)) == nil)
    }

    @Test func theNextOneToEndIsOnTop() {
        var data = AppData()
        for (name, minutes) in [("Long", 30), ("Short", 2), ("Middle", 10)] { data.save(QuickTask(name: name, minutes: minutes, now: now)) }
        #expect(data.quickTasks(at: now).map(\.name) == ["Short", "Middle", "Long"])
        #expect(data.nextQuick(at: now)?.name == "Short")
        #expect(data.nextQuick(at: later(2))?.name == "Middle")
        let short = data.quickTasks(at: now)[0]
        data.removeQuick(short.id)
        #expect(data.quickTasks(at: now).map(\.name) == ["Middle", "Long"])
    }

    @Test func moreTimeLiftsItsSun() {
        var data = AppData()
        let task = QuickTask(name: "Pizza", minutes: 5, now: now)
        data.save(task)
        data.extendQuick(task.id, byMinutes: 5, now: later(4))
        #expect(data.quick[0].end == later(10))
        #expect(abs(data.quick[0].part(at: later(4)) - 0.6) < 0.001)
        // After its end it starts anew. That also works from its notification, when it has already left the page.
        data.extendQuick(task.id, byMinutes: 5, now: later(25))
        #expect(data.quick[0].end == later(30))
        #expect(data.quick[0].part(at: later(25)) == 1)
        #expect(data.quickTasks(at: later(25)).count == 1)
        data.extendQuick(UUID(), byMinutes: 5, now: now)
        data.extendQuick(task.id, byMinutes: 5000, now: later(26))
        #expect(data.quick[0].end == later(26 + 24 * 60), "never more than a day")
    }

    @Test func itRingsOnTheWay() {
        var task = QuickTask(name: "Laundry", minutes: 30, reminders: [20, 10, 10, 30, 45, 0, -5], now: now)
        #expect(task.reminders == [10, 20], "each once, in order, and none at or after the end")
        #expect(task.rings(after: now) == [later(10), later(20), later(30)])
        #expect(task.rings(after: later(10)) == [later(20), later(30)])
        #expect(task.rings(after: later(30)).isEmpty)
        task.extend(byMinutes: 5, now: later(12))
        #expect(task.rings(after: later(12)) == [later(20), later(35)])
        task.extend(byMinutes: 5, now: later(40))
        #expect(task.rings(after: later(40)) == [later(45)], "what rang before does not ring again")
    }

    @Test func itsLengthHasLimits() {
        #expect(QuickTask(minutes: 0, now: now).end == later(1))
        #expect(QuickTask(minutes: 10_000, now: now).end == later(24 * 60))
        #expect(QuickTask(name: "Past", end: later(-50), now: now).end == later(1))
        #expect([1, 59, 60, 75, 120].map(QuickTask.text) == ["1 min", "59 min", "1 h", "1 h 15 min", "2 h"])
    }

    @Test func itsClock() {
        #expect([300, 299.2, 299, 61, 60, 59.5, 0.4, 0, -3].map(QuickTask.clock) == ["5:00", "5:00", "4:59", "1:01", "1:00", "1:00", "0:01", "0:00", "0:00"])
        #expect([3600, 3909, 86_400].map(QuickTask.clock) == ["1:00:00", "1:05:09", "24:00:00"])
    }

    @Test func oneMoreReminderFindsAFreePlace() {
        #expect(QuickTask.nextReminder(for: 30, besides: []) == 15)
        #expect(QuickTask.nextReminder(for: 30, besides: [15]) == 10)
        #expect(QuickTask.nextReminder(for: 30, besides: [15, 10]) == 20)
        #expect(QuickTask.nextReminder(for: 2, besides: []) == 1)
        #expect(QuickTask.nextReminder(for: 2, besides: [1]) == nil)
        #expect(QuickTask.nextReminder(for: 1, besides: []) == nil)
        #expect(QuickTask.reminderChoices(for: 200).last == 180)
    }

    @Test func anEndTimeIsTodayOrTomorrow() {
        func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))! }
        #expect(QuickTask.next(at(1, 14, 30), after: at(25, 14, 5), calendar: calendar) == at(25, 14, 30), "whatever day the time came with")
        #expect(QuickTask.next(at(25, 0, 10), after: at(25, 23, 50), calendar: calendar) == at(26, 0, 10))
        #expect(QuickTask.next(at(25, 14, 5), after: at(25, 14, 5), calendar: calendar) == at(26, 14, 5))
    }

    @Test func itsNotifications() {
        var data = AppData()
        let laundry = QuickTask(name: "Laundry", minutes: 90, reminders: [30], now: now), tea = QuickTask(name: "Tea", minutes: 4, now: now)
        data.save(laundry)
        data.save(tea)
        let plan = NotificationPlan.make(for: data, now: now, calendar: calendar)
        #expect(plan.map(\.title) == ["Tea", "Laundry", "Laundry"])
        #expect(plan.map(\.body) == ["Time is up.", "1 h left.", "Time is up."])
        #expect(plan.map(\.trigger) == [.at(later(4)), .at(later(30)), .at(later(90))])
        #expect(Set(plan.map(\.id)).count == 3)
        #expect(plan.allSatisfy { NotificationPlan.quickTask(in: $0.id) == ($0.title == "Tea" ? tea.id : laundry.id) }, "a tap on it finds its task")
        #expect(NotificationPlan.quickTask(in: "todo.\(tea.id.uuidString).0") == nil)
        // More time moves the one at the end, and leaves nothing behind.
        data.extendQuick(tea.id, byMinutes: 5, now: later(1))
        let new = NotificationPlan.make(for: data, now: later(1), calendar: calendar)
        #expect(new.count == 3 && new[0].id == plan[0].id && new[0].trigger == .at(later(9)))
        data.removeQuick(tea.id)
        #expect(NotificationPlan.make(for: data, now: later(1), calendar: calendar).map(\.title) == ["Laundry", "Laundry"])
        #expect(NotificationPlan.make(for: data, now: later(91), calendar: calendar).isEmpty)
    }

    @Test func manyOfThemLeaveRoomForTheRest() {
        var data = AppData(todos: (1...10).map { TodoItem(title: "To-do \($0)", due: now.addingTimeInterval(Double($0) * 86_400), hasTime: true, reminds: true) })
        for minutes in 1...60 { data.save(QuickTask(minutes: minutes + 5, reminders: [1, 2, 3], now: now)) }
        let plan = NotificationPlan.make(for: data, now: now, calendar: calendar)
        #expect(plan.count <= NotificationPlan.limit)
        #expect(plan.count { $0.id.hasPrefix(NotificationPlan.quickPrefix) } == NotificationPlan.quickCount)
        #expect(plan.count { $0.id.hasPrefix(NotificationPlan.todoPrefix) } == 10)
    }

    @Test func itIsKeptForAnHourAndThenForgotten() throws {
        var data = AppData()
        data.save(QuickTask(name: "Tea", minutes: 4, reminders: [2], now: now))
        let early = data.refresh(now: later(30), calendar: calendar)
        #expect(!early && data.quick.count == 1)
        let late = data.refresh(now: later(64), calendar: calendar)
        #expect(late && data.quick.isEmpty)

        data.save(QuickTask(name: "Tea", minutes: 4, reminders: [2], now: now))
        let file = DataFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("dawnline-\(UUID().uuidString).json"))
        try file.save(data)
        #expect(try file.load() == data)
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        json["quick"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: file.url)
        #expect(try file.load()?.quick.isEmpty == true, "a file from before this version")
    }
}
