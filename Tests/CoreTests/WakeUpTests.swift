@testable import DawnlineCore
import Foundation
import Testing

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()

@Suite struct WakeUpTests {
    private let tasks = [RoutineTask(name: "Drink water", symbol: "s", minutes: 2), RoutineTask(name: "Stretch", symbol: "s", minutes: 5)]

    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 23) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))! }
    private func data(startsAt minutes: Int? = nil) -> AppData {
        var data = AppData(tasks: tasks)
        if let minutes { data.morning = MorningSettings(minutes: minutes, reminds: true) }
        return data
    }

    @Test func itSaysWhatIsFirst() throws {
        let notice = try #require(data().upNotice(at: at(6, 40), calendar: calendar))
        #expect(notice.title == "You're up")
        #expect(notice.body.contains("Drink water is first"))
        #expect(notice.id.hasPrefix(NotificationPlan.morningPrefix), "a tap on it starts the routine")
    }

    @Test func onlyInTheMorning() {
        for (time, says) in [(at(2, 30), false), (at(3), true), (at(13, 59), true), (at(14), false), (at(22), false)] { #expect((data().upNotice(at: time, calendar: calendar) != nil) == says, "\(time)") }
        // Someone who starts at three in the afternoon gets up at another time.
        let late = data(startsAt: 15 * 60)
        for (time, says) in [(at(7), false), (at(11), true), (at(15), true), (at(21), true), (at(21, 1), false)] { #expect((late.upNotice(at: time, calendar: calendar) != nil) == says, "\(time)") }
    }

    /// Whether something is said at each of these times, one after the other.
    private func told(_ data: inout AppData, _ times: [Date]) -> [Bool] {
        var answers: [Bool] = []
        for time in times { answers.append(data.gotUp(at: time, calendar: calendar) != nil) }
        return answers
    }

    @Test func aSecondAlarmCountsAgainButNotTheChargerRightAfterIt() {
        var data = data()
        // An alarm, the charger a minute later, the next alarm, the charger again later in the morning, and the next day.
        let answers = told(&data, [at(6, 30), at(6, 31), at(6, 45), at(8, 31), at(6, 30, day: 24)])
        #expect(answers == [true, false, true, false, true])
        #expect(data.morning.wakeUps == [at(6, 30, day: 24)], "older days are forgotten")
    }

    @Test func whoHasSeenItIsLeftAlone() {
        var data = data()
        let early = data.sawWakeUp(at: at(6), calendar: calendar), first = told(&data, [at(6, 30)])
        let seen = data.sawWakeUp(at: at(6, 32), calendar: calendar), again = data.sawWakeUp(at: at(6, 33), calendar: calendar)
        let later = told(&data, [at(6, 45), at(6, 45, day: 24)])
        #expect(!early && first == [true], "nothing was said before that")
        #expect(seen && !again, "once is enough")
        #expect(later == [false, true], "it is quiet until the next day")
    }

    @Test func aRoutineThatWasStartedNeedsNoNotice() {
        var running = data()
        running.run = RoutineRun(tasks: tasks, now: at(6, 35))
        #expect(running.upNotice(at: at(6, 40), calendar: calendar) == nil)
        var started = data()
        started.morning.lastStart = at(6, 10)
        #expect(started.upNotice(at: at(6, 40), calendar: calendar) == nil)
        started.morning.lastStart = at(6, 10, day: 22)
        #expect(started.upNotice(at: at(6, 40), calendar: calendar) != nil, "that was yesterday")
        #expect(AppData(tasks: []).upNotice(at: at(6, 40), calendar: calendar) == nil, "nothing is planned")
    }

    @Test func aSignalIsRememberedEvenWhenNothingIsSaid() {
        var data = data()
        let night = data.gotUp(at: at(1), calendar: calendar)
        #expect(night == nil && data.morning.upSignal == at(1), "so the page can show that it works")
        #expect(data.morning.wakeUps.isEmpty)
    }

    // MARK: First steps

    @Test func itWaitsUntilSomeoneReallyWalks() {
        #expect(!FirstSteps.isWalking(steps: 0) && !FirstSteps.isWalking(steps: 6), "only reached for the phone")
        #expect(FirstSteps.isWalking(steps: 15) && FirstSteps.isWalking(steps: 400))
    }

    @Test func itEndsByItself() {
        let wait = FirstSteps(start: at(6), hours: 3)
        #expect(wait.end == at(9) && !wait.isOver(at: at(8, 59)) && wait.isOver(at: at(9)))
        #expect(wait.part(at: at(6)) == 0 && wait.part(at: at(7, 30)) == 0.5 && wait.part(at: at(12)) == 1)
        #expect(FirstSteps(start: at(6), hours: 0).end == at(7) && FirstSteps(start: at(6), hours: 99).end == at(14), "never forever, and never at once")
    }

    /// iOS stops what does not tell that it goes on, so the bar has to move with every look.
    @Test func everyLookMovesTheBar() {
        let wait = FirstSteps(start: at(6), hours: 8)
        var last = -1.0
        for look in 0...Int(8 * 3600 / FirstSteps.pause) {
            let part = wait.part(at: at(6).addingTimeInterval(Double(look) * FirstSteps.pause))
            #expect(part > last)
            last = part
        }
    }

    @Test func nobodyIsWaitedForOnceTheRoutineStarted() {
        #expect(data().waitsForSteps(at: at(6), calendar: calendar))
        #expect(!AppData(tasks: []).waitsForSteps(at: at(6), calendar: calendar), "nothing is planned")
        var running = data()
        running.run = RoutineRun(tasks: tasks, now: at(6, 5))
        #expect(!running.waitsForSteps(at: at(6, 6), calendar: calendar))
        var started = data()
        started.morning.lastStart = at(6, 5)
        #expect(!started.waitsForSteps(at: at(8), calendar: calendar))
        #expect(started.waitsForSteps(at: at(6, day: 24), calendar: calendar), "tomorrow is another day")
    }

    @Test func dataOfAnOlderVersionStillOpens() throws {
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(MorningSettings())) as? [String: Any])
        old["wakeUps"] = nil
        old["upSignal"] = nil
        #expect(try JSONDecoder().decode(MorningSettings.self, from: JSONSerialization.data(withJSONObject: old)).wakeUps.isEmpty)
    }

    @Test func theSampleStartsNothing() {
        let sample = AppData(tasks: []).upSample(at: at(6, 40), calendar: calendar)
        #expect(!sample.id.hasPrefix(NotificationPlan.morningPrefix) && sample.title == "You're up")
    }
}
