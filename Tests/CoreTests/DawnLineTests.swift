import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()
private func at(_ hour: Int, _ minute: Int = 0, day: Int = 28) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))! }

@Suite struct DawnLineTests {
    private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-6 }

    @Test func longTasksTakeMoreOfTheWay() {
        let line = DawnLine(lengths: [2, 5, 10, 3])
        #expect(line.marks.count == 4)
        for (mark, wanted) in zip(line.marks, [0.1, 0.35, 0.85, 1]) { #expect(near(mark, wanted)) }
        #expect(near(line.height(task: 0, progress: 0), 0))
        #expect(near(line.height(task: 2, progress: 0.5), 0.6))
        #expect(near(line.height(task: 3, progress: 1), 1))
    }

    /// A one-minute task beside an hour would otherwise have no room for its own tick.
    @Test func shortTasksGetTheirOwnStep() {
        let marks = DawnLine(lengths: [60, 1, 1, 30, 2], least: 0.08).marks
        let steps = zip(marks, [0] + marks).map { $0 - $1 }
        for step in steps { #expect(step > 0.0799) }
        #expect(near(marks.last!, 1))
        #expect(steps[0] > steps[3] && steps[3] > steps[1], "a long task is still a long way")
        #expect(near(steps[1], 0.08) && near(steps[4], 0.08))
    }

    @Test func thereIsRoomForManyTasks() {
        for count in [1, 2, 7, 13, 30, 80] {
            for lengths in [Array(repeating: 1.0, count: count), (1...count).map { Double($0 * $0) }, Array(repeating: 0, count: count)] {
                let marks = DawnLine(lengths: lengths, least: 0.08).marks, floor = min(0.08, 1 / Double(count))
                #expect(marks.count == count && near(marks.last!, 1))
                #expect(zip(marks, [0] + marks).allSatisfy { $0 - $1 > floor - 1e-6 })
            }
        }
        #expect(DawnLine(lengths: []).marks.isEmpty)
        #expect(DawnLine(lengths: []).height(task: 0, progress: 0.5) == 0)
    }

    /// Through a whole routine with every kind of step, the light only climbs.
    @Test func theLightNeverGoesBack() throws {
        let tasks = [2, 5, 1, 12].enumerated().map { RoutineTask(name: "\($0.offset)", symbol: "star", minutes: $0.element) }
        var run = try #require(RoutineRun(tasks: tasks, cooldown: 60, now: at(7)))
        let line = run.dawnLine(least: 0.08)
        var last = -1.0, now = at(7)
        func look(_ message: Comment) {
            let light = run.light(at: now, on: line)
            #expect(light >= last - 1e-9, message)
            #expect((0...1).contains(light))
            last = light
        }
        look("at the start")
        for _ in 0..<60 { now += 1; run.catchUp(to: now); look("while a task runs") }
        run.markDone(tasks[0].id, at: now)
        look("after Done")
        #expect(near(last, line.marks[0]), "what is done is all in the light, however early")
        for _ in 0..<130 { now += 1; run.catchUp(to: now); look("through a cooldown into the next task") }
        run.startNext(after: tasks[1].id, at: now)
        look("after Skip")
        for _ in 0..<200 { now += 1; run.catchUp(to: now); look("a task runs out of time") }
        run.pause(at: now)
        now += 500
        look("while it is paused")
        run.resume(at: now)
        look("when it goes on")
        for _ in 0..<900 { now += 1; run.catchUp(to: now); look("to the end") }
        #expect(run.isOver)
        #expect(last == 1)
    }

    @Test func eveningsAreRemembered() throws {
        let tasks = [RoutineTask(name: "Read", symbol: "book", minutes: 1)]
        func result(startedAt start: Date) -> RoutineResult? {
            var data = AppData(tasks: tasks)
            data.morning.lastStart = start
            data.run = RoutineRun(tasks: tasks, now: start)
            data.run?.markDone(tasks[0].id, at: start + 30)
            #expect(data.isEveningRun(endedAt: start + 30, calendar: calendar) == (DayPart(at: start, calendar: calendar) == .evening))
            data.closeRun(at: start + 60, calendar: calendar)
            return data.routineResult(on: start + 60, calendar: calendar)
        }
        #expect(result(startedAt: at(7))?.wasEvening == false)
        #expect(result(startedAt: at(21, 30))?.wasEvening == true)
        // One from before this was kept.
        let old = try JSONDecoder().decode(RoutineResult.self, from: Data("{\"day\":\"2026-12-28\",\"profile\":\"\(RoutineProfile.mainID.uuidString)\",\"finished\":2,\"total\":2}".utf8))
        #expect(old.wasEvening == nil && old.isComplete)
    }

    @Test func theLookIsRemembered() throws {
        var data = AppData()
        #expect(data.look == .dawn)
        data.look = .classic
        let saved = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: saved).look == .classic)
        var old = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        old["look"] = nil
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old)).look == .dawn)
    }
}

@Suite struct SunLeapTests {
    private let leap = SunLeap(from: Spot(180, 430), to: Spot(369, 415))
    private func far(_ a: Spot, _ b: Spot) -> Double { ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot() }

    @Test func itStartsOnTheLineAndLandsInTheTick() throws {
        #expect(leap.ball(at: 0) == SunLeap.Ball(spot: Spot(180, 430), radius: SunLeap.size))
        let last = try #require(leap.ball(at: SunLeap.landing - 0.0001))
        #expect(far(last.spot, leap.to) < 1)
        #expect(leap.ball(at: SunLeap.landing) == nil)
        #expect(leap.marks(at: SunLeap.length).isEmpty && leap.marks(at: -1).isEmpty)
        let top = stride(from: 0, to: SunLeap.landing, by: 0.01).compactMap { leap.ball(at: $0)?.spot.y }.min()!
        #expect(top < 345, "it really jumps")
    }

    @Test func itNeverJerks() {
        var before = leap.ball(at: 0)!
        for step in 1..<43 {
            let ball = leap.ball(at: Double(step) / 60)!
            #expect(far(ball.spot, before.spot) < 26 && abs(ball.radius - before.radius) < 3)
            before = ball
        }
        for step in 0...200 {
            let time = Double(step) / 60
            #expect(leap.tick(at: time) > 0.7 && leap.tick(at: time) < 1.45)
            #expect(abs(leap.tick(at: time) - leap.tick(at: time + 1.0 / 240)) < 0.45)
        }
        #expect(leap.tick(at: SunLeap.landing) == 1 && abs(leap.tick(at: 3) - 1) < 0.001)
    }

    /// Each piece of its tail touches the next one, also at its fastest.
    @Test func itsTailHasNoGaps() {
        for step in 0..<54 {
            // Its tip, below 3 percent, is too faint to see.
            let discs = leap.marks(at: Double(step) / 60).compactMap { mark -> SunLeap.Ball? in if case .disc(_, let spot, let radius, let opacity) = mark, opacity > 0.03 { SunLeap.Ball(spot: spot, radius: radius) } else { nil } }
            for (one, next) in zip(discs, discs.dropFirst()) { #expect(far(one.spot, next.spot) < one.radius + next.radius) }
        }
    }

    @Test func aNewSunComesUpAndStays() {
        #expect(SunRise.height(at: 0) == 0 && SunRise.height(at: -3) == 0)
        #expect(abs(SunRise.height(at: 1.2) - 1) < 0.01 && SunRise.height(at: 60) == 1)
        let top = stride(from: 0, to: 1, by: 0.01).map { SunRise.height(at: $0) }.max()!
        #expect(top > 1.05 && top < 1.3, "a little bounce")
        #expect(SunRise.marks(at: 0.5, around: Spot(34, 400)).count == 9)
        #expect(SunRise.marks(at: 0, around: Spot(34, 400)).isEmpty && SunRise.marks(at: SunRise.length, around: Spot(34, 400)).isEmpty)
        #expect(SunRise.setting(at: 0) == 1 && SunRise.setting(at: 1) == 0)
    }
}

@Suite struct LitTodoTests {
    private let work = TodoFolder(name: "Work")
    private let now = at(12)

    private func item(_ title: String, in folder: TodoFolder? = nil, due: Date? = nil, doneAt done: Date? = nil) -> TodoItem {
        var item = TodoItem(title: title, due: due)
        item.folderID = folder?.id
        if let done { item.setDone(true, at: done) }
        return item
    }

    private func data(_ todos: [TodoItem], lists: [TodoList] = [], look: Look = .dawn) -> AppData {
        var data = AppData()
        data.todos = todos
        data.lists = lists
        data.folders = [work]
        data.look = look
        return data
    }

    @Test func whatIsDoneTodayLiesInTheLight() {
        let todos = [item("Call"), item("Pay", doneAt: at(9)), item("Report", in: work), item("Mail", in: work, doneAt: at(11)), item("Old", doneAt: at(9, day: 27)), item("Trip", due: at(0, day: 31), doneAt: at(10))]
        let sections = TodoSections(data(todos), now: now, calendar: calendar)
        #expect(sections.today.map(\.title) == ["Call"])
        #expect(sections.folders[0].items.map(\.title) == ["Report"])
        #expect(sections.finished.map(\.title) == ["Mail", "Trip", "Pay"], "the last one first")
        #expect(sections.folders[0].finished.map(\.title) == ["Mail"], "it still belongs to its folder")
        #expect(sections.done.map(\.title) == ["Old"])
        #expect(sections.upcoming.isEmpty)
        #expect(sections.openCount == 2 && !sections.isDay)
        // Nothing is lost, and nothing is there twice.
        let shown = sections.today + sections.finished + sections.done + sections.folders.flatMap { $0.items + $0.upcoming } + sections.upcoming
        #expect(Set(shown.map(\.id)) == Set(todos.map(\.id)) && shown.count == todos.count)
    }

    @Test func theClassicLookLeavesEverythingInItsPlace() {
        let todos = [item("Call"), item("Pay", doneAt: at(9)), item("Mail", in: work, doneAt: at(11))]
        let sections = TodoSections(data(todos, look: .classic), now: now, calendar: calendar)
        #expect(sections.finished.isEmpty && !sections.isDay)
        #expect(sections.today.count == 2 && sections.folders[0].items.count == 1 && sections.folders[0].finished.isEmpty)
        // Very large text leaves it too, whatever was chosen.
        #expect(TodoSections(data(todos), now: now, calendar: calendar, isDawn: false) == sections)
    }

    /// Long enough to see the tick, a row stays where it is. So does one that is unticked.
    @Test func aRowWaitsBeforeItGoes() {
        let ticked = item("Pay", doneAt: at(12)), open = item("Call")
        let before = TodoSections(data([ticked, open]), now: now, calendar: calendar, settling: [ticked.id: now, open.id: now])
        #expect(before.today.map(\.title) == ["Pay"] && before.finished.map(\.title) == ["Call"])
        // The page only turns to day once the last row has got there.
        let other = item("Mail", doneAt: at(10))
        #expect(!TodoSections(data([ticked, other]), now: now, calendar: calendar, settling: [ticked.id: now]).isDay)
        #expect(TodoSections(data([ticked, other]), now: now, calendar: calendar).isDay)
        let after = TodoSections(data([ticked, open]), now: now, calendar: calendar)
        #expect(after.today.map(\.title) == ["Call"] && after.finished.map(\.title) == ["Pay"])
    }

    /// In the light the last one done is the first. One that is unticked has no such time any more, and still keeps its place until it goes.
    @Test func anUntickedRowKeepsItsPlaceUntilItGoes() {
        let first = item("Pay", doneAt: at(9)), last = item("Mail", doneAt: at(11)), unticked = item("Call")
        let sections = TodoSections(data([first, last, unticked]), now: now, calendar: calendar, settling: [unticked.id: at(10)])
        #expect(sections.finished.map(\.title) == ["Mail", "Call", "Pay"])
    }

    /// Someone can have finished to-dos thrown into the bin. A day on which all of them went there is done all the same.
    @Test func doneAndThrownAwayCountsForTheDay() {
        var data = data([item("Pay", doneAt: at(9)), item("Call")])
        data.throwAway(data.todos[0].id, at: at(9))
        #expect(!TodoSections(data, now: now, calendar: calendar).isDay, "one is left")
        data.throwAway(data.todos[0].id, at: at(10))
        #expect(TodoSections(data, now: now, calendar: calendar).isDay)
        #expect(!TodoSections(data, now: at(12, day: 29), calendar: calendar).isDay, "only on that day")
        #expect(!TodoSections(data, now: now, calendar: calendar, isDawn: false).isDay)
    }

    @Test func aListGoesOnceAllOfItIsTicked() {
        let full = TodoList(name: "Shop", entries: [ListEntry(title: "Milk", isDone: true), ListEntry(title: "Eggs", isDone: true)])
        let half = TodoList(name: "Trip", entries: [ListEntry(title: "Socks", isDone: true), ListEntry(title: "Map")])
        let empty = TodoList(name: "Later")
        var inside = full
        inside.id = UUID()
        inside.folderID = work.id
        let sections = TodoSections(data([], lists: [full, half, empty, inside]), now: now, calendar: calendar)
        #expect(sections.finishedLists.map(\.name) == ["Shop"])
        #expect(sections.lists.map(\.name) == ["Trip", "Later"])
        #expect(sections.folders[0].lists.count == 1, "one in a folder stays there")
        #expect(sections.openCount == 1)
    }

    /// The page is day only when there was something to do and nothing is left.
    @Test func allDoneIsDay() {
        #expect(TodoSections(data([item("Pay", doneAt: at(9))]), now: now, calendar: calendar).isDay)
        #expect(!TodoSections(data([]), now: now, calendar: calendar).isDay)
        #expect(!TodoSections(data([item("Trip", due: at(0, day: 31))]), now: now, calendar: calendar).isDay, "nothing was done yet")
        #expect(TodoSections(data([item("Trip", due: at(0, day: 31)), item("Pay", doneAt: at(9))]), now: now, calendar: calendar).isDay, "later is not today")
        #expect(!TodoSections(data([item("Pay", doneAt: at(9)), item("Report", in: work)]), now: now, calendar: calendar).isDay)
        #expect(!TodoSections(data([item("Pay", doneAt: at(9))], lists: [TodoList(name: "Shop", entries: [ListEntry(title: "Milk")])]), now: now, calendar: calendar).isDay)
    }
}
