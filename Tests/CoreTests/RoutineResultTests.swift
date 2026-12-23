import Foundation
import Testing
@testable import DawnlineCore

@Suite struct RoutineResultTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Brussels")!
        return calendar
    }
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 23) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private func data(_ profile: UUID? = nil) -> AppData {
        var tasks = [RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 5), RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 5)]
        for index in tasks.indices { tasks[index].profileID = profile }
        return AppData(tasks: tasks)
    }
    /// Starts at `start` and ticks off the first `count` tasks, skipping the rest.
    private func go(_ data: inout AppData, start: Date, finishing count: Int) {
        let tasks = data.tasks(on: start, calendar: calendar)
        data.run = RoutineRun(tasks: tasks, now: start)
        data.morning.lastStart = start
        for (index, task) in tasks.enumerated() {
            let now = start.addingTimeInterval(Double(index) * 60 + 30)
            if index < count { data.run?.markDone(task.id, at: now) }
            data.run?.startNext(after: task.id, at: now)
        }
    }

    @Test(arguments: [(0, DayPart.evening), (3, .evening), (4, .morning), (11, .morning), (12, .afternoon), (16, .afternoon), (17, .evening), (23, .evening)])
    func theGreetingFollowsTheClock(hour: Int, part: DayPart) { #expect(DayPart(at: at(hour), calendar: calendar) == part) }

    @Test func aFinishedRoutineIsDoneUntilTheNextDay() {
        var data = data()
        go(&data, start: at(7), finishing: 2)
        data.closeRun(at: at(8), calendar: calendar)
        #expect(data.run == nil)
        #expect(data.routineResult(on: at(22), calendar: calendar)?.isComplete == true)
        #expect(data.routineResult(on: at(7, day: 24), calendar: calendar) == nil)
    }

    @Test func aPartOfItSaysHowMuch() {
        var data = data()
        go(&data, start: at(7), finishing: 1)
        data.closeRun(at: at(8), calendar: calendar)
        let result = data.routineResult(on: at(9), calendar: calendar)
        #expect(result?.finished == 1 && result?.total == 2 && result?.isComplete == false)
    }

    @Test func brokenOffOrLeftAloneIsNotDone() {
        var data = data()
        data.run = RoutineRun(tasks: data.tasks, now: at(7))
        data.run?.markDone(data.tasks[0].id, at: at(7, 1))
        data.closeRun(at: at(7, 2), calendar: calendar)
        #expect(data.routineResults.isEmpty)
        // Its time ran out with nobody there.
        go(&data, start: at(8), finishing: 0)
        #expect(data.run?.isOver == true)
        data.closeRun(at: at(9), calendar: calendar)
        #expect(data.routineResults.isEmpty)
    }

    @Test func aRoutineOverMidnightDoesNotCountForTheNextDay() {
        var data = data()
        go(&data, start: at(23, 59), finishing: 2)
        data.closeRun(at: at(0, 5, day: 24), calendar: calendar)
        #expect(data.routineResult(on: at(7, day: 24), calendar: calendar) == nil)
    }

    @Test func doingItAgainTakesNothingAway() {
        var data = data()
        go(&data, start: at(7), finishing: 2)
        data.closeRun(at: at(8), calendar: calendar)
        go(&data, start: at(9), finishing: 1)
        data.closeRun(at: at(10), calendar: calendar)
        #expect(data.routineResult(on: at(11), calendar: calendar)?.isComplete == true)
        #expect(data.routineResults.count == 1)
    }

    @Test func eachProfileHasItsOwn() {
        let work = RoutineProfile(name: "Work")
        var data = data(work.id)
        data.profiles = [work]
        data.currentProfile = work.id
        go(&data, start: at(7), finishing: 2)
        data.closeRun(at: at(8), calendar: calendar)
        #expect(data.routineResult(on: at(9), calendar: calendar) != nil)
        data.currentProfile = nil
        #expect(data.routineResult(on: at(9), calendar: calendar) == nil)
    }

    @Test func itIsSavedAndOldFilesStillOpen() throws {
        var data = data()
        go(&data, start: at(7), finishing: 2)
        data.closeRun(at: at(8), calendar: calendar)
        let bytes = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: bytes) == data)
        var json = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        json["routineResults"] = nil
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: json)).routineResults.isEmpty)
    }
}
