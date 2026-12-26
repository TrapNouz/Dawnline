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

    @Test func aPauseStopsTheClock() {
        var run = newRun()
        run.pause(at: after(2))
        #expect(run.isPaused)
        #expect(run.remaining(at: after(90)) == 180)
        #expect(run.progress(at: after(90)) == 0.4)
        #expect(run.pauseLength(at: after(9)) == 7 * 60)
        let moved = run.catchUp(to: after(90))
        #expect(!moved && run.current == stretch, "the next task waits too")
        run.markDone(stretch.id, at: after(90))
        run.addMinute(to: stretch.id, at: after(90))
        run.startNext(after: stretch.id, at: after(90))
        #expect(run.finished.isEmpty && run.current == stretch)

        run.resume(at: after(90))
        #expect(!run.isPaused && run.pauseLength(at: after(91)) == 0)
        #expect(run.remaining(at: after(90)) == 180)
        #expect(run.progress(at: after(90)) == 0.4)
        run.catchUp(to: after(93))
        #expect(run.current == shower)
        #expect(run.remaining(at: after(93)) == 600)
    }

    @Test func pausingTwiceOrTooLateChangesNothing() {
        var run = newRun()
        run.pause(at: after(1))
        run.pause(at: after(3))
        #expect(run.pauseLength(at: after(4)) == 180, "it counts from the first tap")
        run.resume(at: after(4))
        run.resume(at: after(10))
        #expect(run.remaining(at: after(4)) == 240)
        var over = newRun()
        over.pause(at: after(60))
        #expect(over.isOver && !over.isPaused)
    }

    @Test func aCooldownCanBePausedToo() {
        var run = cooling(180)
        run.markDone(stretch.id, at: after(2))
        run.pause(at: after(3))
        run.resume(at: after(13))
        #expect(run.isResting && run.remaining(at: after(13)) == 120)
    }

    @Test func aPausedRunIsSaved() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        var data = AppData(tasks: [stretch, shower, eat], run: newRun())
        data.run?.pause(at: after(1))
        #expect(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data)) == data)
        data.refresh(now: after(60), calendar: calendar)
        #expect(data.run?.isPaused == true, "an hour is fine")
        data.refresh(now: after(26 * 60), calendar: calendar)
        #expect(data.run == nil, "the next day starts fresh")
    }

    /// 5, 10 and 12 minutes, with a cooldown between them.
    private func cooling(_ seconds: Int) -> RoutineRun { RoutineRun(tasks: [stretch, shower, eat], cooldown: seconds, now: start)! }

    @Test func doneStartsTheCooldownAndDropsTheTimeThatWasLeft() {
        var run = cooling(60)
        run.markDone(stretch.id, at: after(2))
        #expect(run.isResting)
        #expect(run.current == stretch)
        #expect(run.finished == [stretch.id])
        #expect(run.remaining(at: after(2)) == 60, "not the three minutes that were left")
        #expect(run.progress(at: after(2.5)) == 0.5)
        #expect(run.expectedEnd == after(3 + 10 + 1 + 12))
        run.catchUp(to: after(2.9))
        #expect(run.isResting)
        run.catchUp(to: after(3))
        #expect(!run.isResting && run.current == shower)
        #expect(run.endsAt == after(13))
    }

    @Test func aTaskWhoseTimeIsUpGetsACooldownToo() {
        var run = cooling(120)
        #expect(run.upcoming.map(\.start) == [after(7), after(19)])
        #expect(run.expectedEnd == after(31))
        run.catchUp(to: after(5))
        #expect(run.isResting && run.current == stretch && run.finished.isEmpty)
        #expect(run.remaining(at: after(5)) == 120)
        #expect(run.upcoming.map(\.start) == [after(7), after(19)], "nothing moves")
        run.catchUp(to: after(18))
        #expect(run.isResting && run.current == shower, "right after the app was closed for a while")
        run.catchUp(to: after(500))
        #expect(run.endedAt == after(31), "and none after the last task")
    }

    @Test func withoutACooldownTheNextTaskStartsAtOnce() {
        var run = newRun()
        run.markDone(stretch.id, at: after(2))
        #expect(!run.isResting && run.current == shower)
        #expect(run.finished == [stretch.id])
        #expect(run.endsAt == after(12))
    }

    @Test func aCooldownCanBeLongerOrCutShort() {
        var run = cooling(60)
        run.markDone(stretch.id, at: after(2))
        run.addMinute(to: stretch.id, at: after(2.5))
        #expect(run.isResting && run.endsAt == after(4))
        run.startNext(after: stretch.id, at: after(3))
        #expect(run.current == shower && !run.isResting)
        #expect(run.endsAt == after(13))
        #expect(run.expectedEnd == after(26))
        run.startNext(after: shower.id, at: after(4))
        #expect(run.current == eat && !run.isResting, "skipping goes straight on")
        run.markDone(eat.id, at: after(5))
        #expect(run.endedAt == after(5))
    }

    @Test func changingTheCooldownCountsFromTheNextOne() {
        var data = AppData(tasks: [stretch, shower, eat], run: cooling(60))
        #expect(data.minutes(of: data.tasks) == 29)
        data.run?.markDone(stretch.id, at: after(2))
        data.setCooldown(300)
        #expect(data.run?.endsAt == after(3), "the one going on stays")
        #expect(data.run?.expectedEnd == after(3 + 10 + 5 + 12))
        #expect(data.minutes(of: data.tasks) == 37)
        #expect(data.minutes(of: []) == 0)
        data.setCooldown(30)
        #expect(data.minutes(of: [stretch, shower]) == 16, "half a minute counts as one")
    }

    @Test func aRunSavedBeforeCooldownsStillOpens() throws {
        let data = AppData(tasks: [stretch], run: newRun())
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        var run = try #require(object["run"] as? [String: Any])
        run["cooldown"] = nil
        object["run"] = run
        object["running"] = nil
        let old = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.running == RunSettings())
        #expect(old.run?.cooldown == 60)
        #expect(old.run?.endsAt == data.run?.endsAt)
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
        #expect(run.finished == [stretch.id], "its time ran out in this moment, and the tap was meant for it")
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

    /// Counted from the first date, one by one, as it was done before.
    @Test(arguments: [Repeat.daily, .weekdays, .weekly, .monthly]) func findsTheNextDateHoweverLongItHasRepeated(_ repeats: Repeat) {
        for (first, hour) in [(day(2025, 1, 31, 0), 0), (day(2024, 2, 29, 23, 30), 23), (day(2026, 3, 8, 2, 30), 2)] {
            let item = TodoItem(title: "Pills", due: first, hasTime: hour > 0, repeats: repeats)
            for ahead in stride(from: 0, to: 900, by: 83) {
                let date = calendar.date(byAdding: .day, value: ahead, to: day(2026, 12, 1, 14))!, floor = calendar.startOfDay(for: date)
                let all = (1...2000).lazy.map { step in
                    repeats == .monthly ? calendar.date(byAdding: .month, value: step, to: first)! : calendar.date(byAdding: .day, value: repeats == .weekly ? step * 7 : step, to: first)!
                }
                let wanted = all.first { calendar.startOfDay(for: $0) > floor && (repeats != .weekdays || (2...6).contains(calendar.component(.weekday, from: $0))) }
                #expect(item.nextDue(after: date, calendar: calendar) == wanted)
            }
        }
    }

    @Test func aFinishedOneWithANewDateIsOpenAgain() {
        var item = TodoItem(title: "Rent", due: day(2026, 12, 23), reminds: true)
        item.setDone(true, at: start)
        var same = item
        same.reschedule(due: day(2026, 12, 23), hasTime: false, repeats: .never, now: start, calendar: calendar)
        #expect(same.isDone)
        var past = item
        past.reschedule(due: day(2026, 12, 20), hasTime: false, repeats: .never, now: start, calendar: calendar)
        #expect(past.isDone)
        item.reschedule(due: day(2027, 1, 2), hasTime: false, repeats: .never, now: start, calendar: calendar)
        #expect(!item.isDone)
        #expect(item.upcomingReminders(now: start, calendar: calendar).count == 1)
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
        var data = AppData(todos: [someday, tomorrow, old, ticked, timed, urgent, late])
        data.look = .classic
        #expect(TodoSections(data, now: start, calendar: calendar).today.map(\.title) == ["Late", "Ticked", "Dentist", "Urgent", "Someday"], "ticking does not move it")
        data.look = .dawn
        let s = TodoSections(data, now: start, calendar: calendar)
        #expect(s.today.map(\.title) == ["Late", "Dentist", "Urgent", "Someday"])
        #expect(s.finished.map(\.title) == ["Ticked"])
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

    /// iOS keeps files closed until the phone was unlocked once. Starting fresh then would write over everything.
    @Test func aFileThatIsNotGivenOutStaysWhereItIs() throws {
        let f = file()
        // A folder in its place can't be read either.
        try FileManager.default.createDirectory(at: f.url, withIntermediateDirectories: true)
        #expect(throws: DataFile.Locked.self) { try f.load() }
        #expect(FileManager.default.fileExists(atPath: f.url.path))
        try f.setAside()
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
        #expect(plan.map(\.title) == ["Shower", "Breakfast", "Routine finished"])
        #expect(plan.map(\.trigger) == [.at(after(5)), .at(after(15)), .at(after(27))])
    }

    @Test func morningsOnlyOnDaysWithTasks() {
        let data = AppData(tasks: [RoutineTask(name: "Run", symbol: "s", minutes: 20, weekdays: [2, 4])], morning: MorningSettings(minutes: 6 * 60 + 45, reminds: true))
        let plan = NotificationPlan.make(for: data, now: start, calendar: calendar)
        #expect(plan.count == 2)
        for weekday in [2, 4] { #expect(plan.contains { $0.trigger == .weekly(weekday: weekday, hour: 6, minute: 45) }) }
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

@Suite struct RunNotificationTests {
    private func plan(_ data: AppData, at now: Date) -> [PlannedNotification] { NotificationPlan.make(for: data, now: now, calendar: calendar) }
    private func data(cooldown: Int) -> AppData {
        var data = AppData(tasks: [stretch, shower], run: RoutineRun(tasks: [stretch, shower], cooldown: cooldown, now: start))
        data.running.cooldown = cooldown
        return data
    }

    @Test func saysWhenATaskIsOverAndWhenTheNextStarts() {
        var data = data(cooldown: 120)
        #expect(plan(data, at: after(1)).map(\.trigger) == [.at(after(5)), .at(after(7)), .at(after(17))])
        #expect(plan(data, at: after(1)).map(\.title) == ["Stretch: time is up", "Shower", "Routine finished"])
        #expect(plan(data, at: after(1)).first?.body == "Shower starts in 2 min.")
        data.run?.markDone(stretch.id, at: after(2))
        #expect(plan(data, at: after(2)).map(\.trigger) == [.at(after(4)), .at(after(14))], "the person knows it is done")
        #expect(plan(self.data(cooldown: 0), at: after(1)).map(\.trigger) == [.at(after(5)), .at(after(15))])
    }

    @Test func aPauseRemindsEveryFiveMinutes() {
        var data = data(cooldown: 60)
        data.run?.pause(at: after(2))
        let all = plan(data, at: after(2))
        #expect(all.count == 24)
        #expect(all.first?.trigger == .at(after(7)))
        #expect(all.dropFirst().first?.trigger == .at(after(12)))
        #expect(all.last?.trigger == .at(after(122)))
        #expect(all.first?.title == "Your routine is paused")
        #expect(all.first?.body == "3 min left for Stretch. Tap to go on.")
        #expect(all.allSatisfy { $0.id.hasPrefix(NotificationPlan.pausedPrefix) && $0.id.hasPrefix(NotificationPlan.runPrefix) })
        // Looking at the app without going on does not start the five minutes again.
        #expect(plan(data, at: after(8)).first?.trigger == .at(after(12)))

        var off = data
        off.running.remindsWhenPaused = false
        #expect(plan(off, at: after(2)).isEmpty)
        data.run?.resume(at: after(20))
        #expect(!plan(data, at: after(20)).contains { $0.id.hasPrefix(NotificationPlan.pausedPrefix) })

        data.run?.markDone(stretch.id, at: after(20))
        data.run?.pause(at: after(20.5))
        #expect(plan(data, at: after(21)).first?.body == "Shower is next. Tap to go on.")
    }

    @Test func aLongRoutineLeavesRoom() {
        let tasks = (1...40).map { RoutineTask(name: "\($0)", symbol: "s", minutes: 5) }
        var data = AppData(tasks: tasks, run: RoutineRun(tasks: tasks, cooldown: 60, now: start), morning: MorningSettings(reminds: true, repeats: true))
        data.todos = (1...40).map { TodoItem(title: "\($0)", due: after(Double($0) * 60), hasTime: true, reminds: true) }
        let all = plan(data, at: start)
        #expect(all.count <= NotificationPlan.limit)
        #expect(Set(all.map(\.id)).count == all.count)
        #expect(all.filter { $0.id.hasPrefix(NotificationPlan.todoPrefix) }.count >= 16)
        data.run?.pause(at: start)
        #expect(plan(data, at: start).count <= NotificationPlan.limit)
    }
}

@Suite struct StartTimeTests {
    /// Wednesday 23 December 2026. The routine is at 7:00, every day.
    private func data(repeats: Bool = true, opens: Bool = true) -> AppData {
        AppData(tasks: [stretch, shower], morning: MorningSettings(minutes: 7 * 60, reminds: true, repeats: repeats, startsOnOpen: opens))
    }
    private func at(_ hour: Int, _ minute: Int = 0, day date: Int = 23) -> Date { day(2026, 12, date, hour, minute) }
    private func times(_ plan: [PlannedNotification]) -> [Date] {
        plan.compactMap { if case .at(let date) = $0.trigger { date } else { nil } }
    }

    @Test func comesBackEveryTwoMinutesForAnHour() {
        let plan = NotificationPlan.make(for: data(), now: at(6), calendar: calendar)
        let today = times(plan).filter { $0 < at(12) }
        #expect(today.count == 30)
        #expect(today.first == at(7, 2))
        #expect(today.dropFirst().first == at(7, 4))
        #expect(today.last == at(8))
        // The first one, at 7:00, is among the weekly ones.
        #expect(plan.contains { $0.trigger == .weekly(weekday: 4, hour: 7, minute: 0) })
        // Tomorrow has some too, for when the app stays closed all day.
        #expect(times(plan).contains(at(7, 2, day: 24)))
        #expect(plan.count <= NotificationPlan.limit)
        #expect(Set(plan.map(\.id)).count == plan.count)
        #expect(plan.allSatisfy { $0.id.hasPrefix(NotificationPlan.morningPrefix) })
    }

    @Test func comesOnlyOnceWhenThatIsOff() {
        let plan = NotificationPlan.make(for: data(repeats: false), now: at(6), calendar: calendar)
        #expect(plan.count == 7)
        #expect(times(plan).isEmpty)
        var off = data()
        off.morning.reminds = false
        #expect(NotificationPlan.make(for: off, now: at(6), calendar: calendar).isEmpty)
    }

    @Test func stopsForTheDayOnceTheAppIsOpened() {
        var data = data()
        let early = data.answerMorning(at: at(6, 59), calendar: calendar), first = data.answerMorning(at: at(7, 5), calendar: calendar)
        let again = data.answerMorning(at: at(7, 6), calendar: calendar)
        #expect(!early)
        #expect(first)
        #expect(!again)
        let plan = NotificationPlan.make(for: data, now: at(7, 5), calendar: calendar)
        #expect(times(plan).min() == at(7, 2, day: 24))
        // The next morning is a new one.
        #expect(!data.isAnswered(data.routine(nil), at: at(7, day: 24), calendar: calendar))
        let tomorrow = data.answerMorning(at: at(7, day: 24), calendar: calendar)
        #expect(tomorrow)
    }

    /// Switched on at 10:00 it stands at 7:00, which is over. Then the time is set to 10:05.
    @Test func aTimeChosenForLaterTodayStillComesToday() {
        var data = data()
        data.morning.reminds = false
        func choose(at now: Date, _ edit: (inout AppData) -> Void) {
            let old = data
            edit(&data)
            data.renewMorning(since: old, at: now, calendar: calendar)
            data.answerMorning(at: now, calendar: calendar)
        }
        choose(at: at(10)) { $0.morning.reminds = true }
        #expect(data.isAnswered(data.routine(nil), at: at(10), calendar: calendar))
        choose(at: at(10, 1)) { $0.morning.minutes = 10 * 60 + 5 }
        #expect(!data.isAnswered(data.routine(nil), at: at(10, 1), calendar: calendar))
        let plan = NotificationPlan.make(for: data, now: at(10, 1), calendar: calendar)
        #expect(plan.contains { $0.trigger == .weekly(weekday: 4, hour: 10, minute: 5) })
        #expect(times(plan).min() == at(10, 7))
        #expect(data.startsOnOpening(at: at(10, 5), calendar: calendar))

        // Also after today's routine was done.
        data.morning.lastStart = at(10, 6)
        choose(at: at(12)) { $0.morning.minutes = 13 * 60 }
        #expect(NotificationPlan.make(for: data, now: at(12), calendar: calendar).contains { $0.trigger == .weekly(weekday: 4, hour: 13, minute: 0) })

        // Other changes, a time that is over, and a routine that is still going leave today as it is.
        data.morning.lastStart = at(12, 30)
        choose(at: at(12, 31)) { $0.tasks.removeLast() }
        #expect(data.isAnswered(data.routine(nil), at: at(12, 31), calendar: calendar))
        choose(at: at(12, 32)) { $0.morning.minutes = 8 * 60 }
        #expect(data.isAnswered(data.routine(nil), at: at(12, 32), calendar: calendar))
        data.run = RoutineRun(tasks: [stretch, shower], now: at(12, 30))
        choose(at: at(12, 33)) { $0.morning.minutes = 14 * 60 }
        #expect(data.isAnswered(data.routine(nil), at: at(12, 33), calendar: calendar))
    }

    @Test func startedEarlyMeansNoNotificationThatDay() {
        var data = data()
        data.morning.lastStart = at(6, 30)
        let plan = NotificationPlan.make(for: data, now: at(6, 31), calendar: calendar)
        #expect(!plan.contains { $0.trigger == .weekly(weekday: 4, hour: 7, minute: 0) })
        #expect(plan.first { $0.id.hasPrefix(NotificationPlan.morningPrefix + "4.") }?.trigger == .at(at(7, day: 30)))
        #expect(times(plan).filter { $0 < at(0, day: 24) }.isEmpty)
        // Back to every week afterwards.
        let later = NotificationPlan.make(for: data, now: at(9), calendar: calendar)
        #expect(later.contains { $0.trigger == .weekly(weekday: 4, hour: 7, minute: 0) })
    }

    @Test func openingStartsTheRoutineOnlyAroundItsTimeAndOnce() {
        var data = data()
        #expect(!data.startsOnOpening(at: at(3), calendar: calendar))
        #expect(!data.startsOnOpening(at: at(5, 59), calendar: calendar))
        #expect(data.startsOnOpening(at: at(6), calendar: calendar))
        #expect(data.startsOnOpening(at: at(7, 20), calendar: calendar))
        #expect(data.startsOnOpening(at: at(11), calendar: calendar))
        #expect(!data.startsOnOpening(at: at(11, 1), calendar: calendar))
        data.morning.lastStart = at(7)
        #expect(!data.startsOnOpening(at: at(7, 30), calendar: calendar), "ended or finished: not again")
        #expect(data.startsOnOpening(at: at(7, day: 24), calendar: calendar))
    }

    @Test func openingDoesNothingWithoutTheOptionATimeOrTasks() {
        #expect(!data(opens: false).startsOnOpening(at: at(7), calendar: calendar))
        var data = data()
        data.morning.reminds = false
        #expect(!data.startsOnOpening(at: at(7), calendar: calendar))
        data.morning.reminds = true
        data.run = RoutineRun(tasks: [stretch], now: at(6, 50))
        #expect(!data.startsOnOpening(at: at(7), calendar: calendar), "one is already going")
        // Only on Mondays.
        let monday = AppData(tasks: [RoutineTask(name: "Run", symbol: "s", minutes: 20, weekdays: [2])],
                             morning: MorningSettings(minutes: 7 * 60, reminds: true, repeats: true, startsOnOpen: true))
        #expect(!monday.startsOnOpening(at: at(7), calendar: calendar))
        #expect(times(NotificationPlan.make(for: monday, now: at(6), calendar: calendar)).min() == at(7, 2, day: 28))
    }

    @Test func toDosKeepTheirPlace() {
        var data = data()
        data.run = RoutineRun(tasks: (1...30).map { RoutineTask(name: "\($0)", symbol: "s", minutes: 5) }, now: at(7))
        data.morning.lastStart = at(7)
        data.todos = (1...40).map { TodoItem(title: "\($0)", due: at(9).addingTimeInterval(Double($0) * 60), hasTime: true, reminds: true) }
        let plan = NotificationPlan.make(for: data, now: at(7), calendar: calendar)
        #expect(plan.count == NotificationPlan.limit)
        #expect(plan.filter { $0.id.hasPrefix(NotificationPlan.todoPrefix) }.map(\.title) == (1...16).map(String.init))
        #expect(times(plan).contains(at(7, 2, day: 24)))
    }

    @Test func savedDataFromBeforeStillOpensAndAsksOnce() throws {
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(data())) as? [String: Any])
        object["morning"] = ["minutes": 420, "reminds": true]
        object["hasSeenIntro"] = nil
        let old = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.morning == MorningSettings(minutes: 420, reminds: true))
        #expect(!old.hasSeenIntro)
        var new = data()
        new.morning.lastStart = at(7)
        #expect(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(new)) == new)
    }
}
