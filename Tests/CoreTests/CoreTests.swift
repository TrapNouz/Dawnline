import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()

private func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

private let start = day(2026, 12, 23, 7)
private func after(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

private let stretch = RoutineTask(name: "Stretch", symbol: "s", minutes: 5)
private let shower = RoutineTask(name: "Shower", symbol: "s", minutes: 10)
private let eat = RoutineTask(name: "Breakfast", symbol: "s", minutes: 12)
private func newRun() -> RoutineRun { RoutineRun(tasks: [stretch, shower, eat], now: start)! }

@Suite struct RunTests {
    @Test func needsATask() { #expect(RoutineRun(tasks: [], now: start) == nil) }

    @Test func countsDownToTheNextTask() {
        let run = newRun()
        #expect(run.remaining(at: after(2)) == 180)
        #expect(run.progress(at: after(2.5)) == 0.5)
        #expect(run.next == shower)
    }

    @Test func nextTaskStartsByItselfAndUnfinishedStaysUnfinished() {
        var run = newRun()
        let early = run.catchUp(to: after(4.9))
        #expect(!early)
        let onTime = run.catchUp(to: after(5))
        #expect(onTime)
        #expect(run.current == shower)
        #expect(run.finished.isEmpty)
        #expect(run.remaining(at: after(5)) == 600)
    }

    @Test func finishingEarlyGivesFreeTimeThenMovesOn() {
        var run = newRun()
        run.markDone(stretch.id, at: after(2))
        #expect(run.isResting)
        #expect(run.current == stretch)
        #expect(run.remaining(at: after(2)) == 180)
        run.catchUp(to: after(5))
        #expect(run.current == shower)
        #expect(!run.isResting)
        #expect(run.finished == [stretch.id])
    }

    @Test func startingTheNextTaskEarlyPullsEverythingForward() {
        var run = newRun()
        run.markDone(stretch.id, at: after(2))
        run.startNext(after: stretch.id, at: after(3))
        #expect(run.current == shower)
        #expect(run.endsAt == after(13))
        #expect(run.expectedEnd == after(25))
    }

    @Test func addingAMinutePushesEverythingBack() {
        var run = newRun()
        run.addMinute(to: stretch.id, at: after(1))
        #expect(run.endsAt == after(6))
        #expect(run.upcoming.map(\.start) == [after(6), after(16)])
        #expect(run.expectedEnd == after(28))
    }

    @Test func aLateTapDoesNotTouchTheNextTask() {
        var run = newRun()
        run.markDone(stretch.id, at: after(5))
        #expect(run.current == shower)
        #expect(run.finished.isEmpty)
        run.startNext(after: stretch.id, at: after(5.1))
        run.addMinute(to: stretch.id, at: after(5.1))
        #expect(run.current == shower)
        #expect(run.endsAt == after(15))
    }

    @Test func staysRightAfterTheAppWasClosed() {
        var run = newRun()
        run.catchUp(to: after(16))
        #expect(run.current == eat)
        #expect(run.startedAt == after(15))
        run.catchUp(to: after(500))
        #expect(run.isOver)
        #expect(run.endedAt == after(27))
        #expect(run.upcoming.isEmpty)
    }

    @Test func finishingTheLastTaskEndsTheMorning() {
        var run = newRun()
        run.startNext(after: stretch.id, at: after(1))
        run.startNext(after: shower.id, at: after(2))
        run.markDone(eat.id, at: after(3))
        #expect(run.isOver)
        #expect(run.endedAt == after(3))
        #expect(run.finished == [eat.id])
    }

    @Test func skippingTheLastTaskEndsTheMorning() {
        var run = RoutineRun(tasks: [stretch], now: start)!
        run.startNext(after: stretch.id, at: after(1))
        #expect(run.isOver)
        #expect(run.finished.isEmpty)
    }

    @Test func aTaskAddedDuringTheRunComesLast() {
        var run = newRun()
        let read = RoutineTask(name: "Read", symbol: "s", minutes: 3)
        run.append(read)
        #expect(run.upcoming.last?.task == read)
        #expect(run.expectedEnd == after(30))
    }
}

@Suite struct TodoTests {
    @Test func weeklyComesBackTheDayAfter() {
        var item = TodoItem(title: "Water the plants", due: day(2026, 12, 23), repeats: .weekly)
        item.setDone(true, at: day(2026, 12, 23, 10))
        let sameDay = item.rollOver(now: day(2026, 12, 23, 23, 59), calendar: calendar)
        #expect(!sameDay)
        #expect(item.isDone)
        let nextDay = item.rollOver(now: day(2026, 12, 24, 6), calendar: calendar)
        #expect(nextDay)
        #expect(!item.isDone)
        #expect(item.due == day(2026, 12, 30))
    }

    @Test func doneLateSkipsMissedDays() {
        let item = TodoItem(title: "Vitamins", due: day(2026, 12, 20, 8), hasTime: true, repeats: .daily)
        #expect(item.nextDue(after: day(2026, 12, 23, 9), calendar: calendar) == day(2026, 12, 24, 8))
    }

    @Test func doneEarlyDoesNotRepeatTheSameDate() {
        let item = TodoItem(title: "Rent", due: day(2026, 12, 25), repeats: .weekly)
        #expect(item.nextDue(after: day(2026, 12, 23), calendar: calendar) == day(2027, 1, 1))
    }

    @Test func weekdaysSkipTheWeekend() {
        let item = TodoItem(title: "Pack lunch", due: day(2026, 12, 25), repeats: .weekdays)
        #expect(item.nextDue(after: day(2026, 12, 25), calendar: calendar) == day(2026, 12, 28))
    }

    @Test func monthlyKeepsTheThirtyFirst() {
        var item = TodoItem(title: "Rent", due: day(2027, 1, 31), repeats: .monthly)
        item.setDone(true, at: day(2027, 1, 31))
        item.rollOver(now: day(2027, 2, 1), calendar: calendar)
        #expect(item.due == day(2027, 2, 28))
        item.setDone(true, at: day(2027, 2, 28))
        item.rollOver(now: day(2027, 3, 1), calendar: calendar)
        #expect(item.due == day(2027, 3, 31))
    }

    @Test func keepsItsTimeAcrossTheClockChange() {
        let item = TodoItem(title: "Pills", due: day(2027, 3, 13, 8), hasTime: true, repeats: .daily)
        #expect(item.nextDue(after: day(2027, 3, 13, 9), calendar: calendar) == day(2027, 3, 14, 8))
    }

    @Test func withoutADateThereIsNoRepeatOrReminder() {
        var item = TodoItem(title: "Read", due: day(2026, 12, 25), reminds: true, repeats: .daily)
        item.schedule(due: nil, hasTime: true, repeats: .daily)
        #expect(item.repeats == .never)
        #expect(!item.hasTime)
        #expect(!item.reminds)
        #expect(item.upcomingReminders(now: start, calendar: calendar).isEmpty)
    }

    @Test func groupsAndSorts() {
        let late = TodoItem(title: "Late", due: day(2026, 12, 20))
        let timed = TodoItem(title: "Dentist", due: day(2026, 12, 23, 10, 30), hasTime: true)
        let someday = TodoItem(title: "Someday")
        let urgent = TodoItem(title: "Urgent", priority: .high)
        let tomorrow = TodoItem(title: "Tomorrow", due: day(2026, 12, 24))
        var ticked = TodoItem(title: "Ticked", due: day(2026, 12, 23))
        ticked.setDone(true, at: start)
        var old = TodoItem(title: "Old")
        old.setDone(true, at: day(2026, 12, 22, 12))
        let s = TodoSections(AppData(todos: [someday, tomorrow, old, ticked, timed, urgent, late]), now: start, calendar: calendar)
        #expect(s.today.map(\.title) == ["Late", "Ticked", "Dentist", "Urgent", "Someday"])
        #expect(s.upcoming.map(\.title) == ["Tomorrow"])
        #expect(s.done.map(\.title) == ["Old"])
    }
}

@Suite struct DataTests {
    private func file() -> DataFile {
        DataFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("dawnline-\(UUID().uuidString)/data.json"))
    }

    @Test func savesAndLoadsEverything() throws {
        var data = AppData(tasks: RoutinePreset.all[1].makeTasks())
        data.suggestsPresets = true
        data.run = RoutineRun(tasks: data.tasks, now: start)
        data.setWater(ml: 1000, on: start, calendar: calendar)
        data.todos = [TodoItem(title: "Dentist", due: start.addingTimeInterval(0.25), hasTime: true, reminds: true, repeats: .monthly, priority: .high)]
        data.lists = [TodoList(name: "Groceries", entries: [ListEntry(title: "Eggs", isDone: true)])]
        let f = file()
        #expect(try f.load() == nil)
        try f.save(data)
        #expect(try f.load() == data)
    }

    @Test func aDamagedFileIsKept() throws {
        let f = file(), folder = f.url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{\"nope\":".utf8).write(to: f.url)
        #expect(throws: (any Error).self) { try f.load() }
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(left.count == 1)
        #expect(left[0].contains("unreadable"))
        #expect(try f.load() == nil)
    }

    @Test func waterCountsPerDay() {
        var data = AppData()
        data.setWater(ml: 500, on: day(2026, 12, 23, 23, 59), calendar: calendar)
        #expect(data.waterML(on: start, calendar: calendar) == 500)
        #expect(data.waterML(on: day(2026, 12, 24), calendar: calendar) == 0)
        data.setWater(ml: -5, on: start, calendar: calendar)
        #expect(data.waterML(on: start, calendar: calendar) == 0)
    }

    @Test func yesterdaysMorningIsCleared() {
        var data = AppData(tasks: [stretch], run: RoutineRun(tasks: [stretch], now: start))
        let ended = data.refresh(now: after(6), calendar: calendar)
        #expect(ended)
        #expect(data.run?.isOver == true)
        let cleared = data.refresh(now: day(2026, 12, 24, 7), calendar: calendar)
        #expect(cleared)
        #expect(data.run == nil)
    }

    @Test func tasksFollowTheirDays() {
        let weekend = RoutineTask(name: "Sleep in", symbol: "s", minutes: 5, weekdays: [1, 7])
        let data = AppData(tasks: [stretch, weekend])
        #expect(data.tasks(on: start, calendar: calendar) == [stretch])
        #expect(data.tasks(on: day(2026, 12, 26), calendar: calendar) == [stretch, weekend])
    }
}

@Suite struct NotificationTests {
    @Test func announcesEachTaskAndTheEnd() {
        let data = AppData(tasks: [stretch, shower, eat], run: newRun())
        let plan = NotificationPlan.make(for: data, now: after(1), calendar: calendar)
        #expect(plan.map(\.title) == ["Shower", "Breakfast", "Morning done"])
        #expect(plan.map(\.trigger) == [.at(after(5)), .at(after(15)), .at(after(27))])
    }

    @Test func morningsOnlyOnDaysWithTasks() {
        let data = AppData(tasks: [RoutineTask(name: "Run", symbol: "s", minutes: 20, weekdays: [2, 4])], morning: MorningSettings(minutes: 6 * 60 + 45, reminds: true))
        let plan = NotificationPlan.make(for: data, now: start, calendar: calendar)
        #expect(plan.map(\.trigger) == [.weekly(weekday: 2, hour: 6, minute: 45), .weekly(weekday: 4, hour: 6, minute: 45)])
    }

    @Test func remindsAtTheTimeOrAtNine() {
        let timed = TodoItem(title: "Dentist", due: day(2026, 12, 23, 10, 30), hasTime: true, reminds: true)
        let allDay = TodoItem(title: "Parcel", due: day(2026, 12, 23), reminds: true)
        let past = TodoItem(title: "Past", due: day(2026, 12, 22), reminds: true)
        let quiet = TodoItem(title: "Quiet", due: day(2026, 12, 24))
        let plan = NotificationPlan.make(for: AppData(todos: [timed, allDay, past, quiet]), now: start, calendar: calendar)
        #expect(plan.map(\.title) == ["Parcel", "Dentist"])
        #expect(plan.map(\.trigger) == [.at(day(2026, 12, 23, 9)), .at(day(2026, 12, 23, 10, 30))])
    }

    @Test func aTickedRepeatingTodoRemindsNextTime() {
        var item = TodoItem(title: "Plants", due: day(2026, 12, 23, 18), hasTime: true, reminds: true, repeats: .weekly)
        item.setDone(true, at: start)
        #expect(item.upcomingReminders(now: start, calendar: calendar).first == day(2026, 12, 30, 18))
        var once = TodoItem(title: "Once", due: day(2026, 12, 23, 18), hasTime: true, reminds: true)
        once.setDone(true, at: start)
        #expect(once.upcomingReminders(now: start, calendar: calendar).isEmpty)
    }

    @Test func aForgottenDailyTodoKeepsReminding() {
        let item = TodoItem(title: "Pills", due: day(2026, 12, 21, 8), hasTime: true, reminds: true, repeats: .daily)
        let dates = item.upcomingReminders(now: start, calendar: calendar, count: 3)
        #expect(dates == [day(2026, 12, 23, 8), day(2026, 12, 24, 8), day(2026, 12, 25, 8)])
    }

    @Test func staysWithinTheSystemLimitAndKeepsTheSoonest() {
        var data = AppData(tasks: [stretch, shower], run: RoutineRun(tasks: [stretch, shower], now: start), morning: MorningSettings(reminds: true))
        data.todos = (1...100).reversed().map { TodoItem(title: "\($0)", due: start.addingTimeInterval(Double($0) * 3600), hasTime: true, reminds: true) }
        let plan = NotificationPlan.make(for: data, now: start, calendar: calendar)
        #expect(plan.count == 64)
        #expect(plan.filter { $0.id.hasPrefix(NotificationPlan.todoPrefix) }.first?.title == "1")
        #expect(Set(plan.map(\.id)).count == 64)
    }
}
