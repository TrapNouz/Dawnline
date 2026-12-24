import Foundation
import Testing
@testable import DawnlineCore

private let brussels: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Brussels")!
    return calendar
}()

/// A phone with the app on it. It does what the app does: every change goes through `change`, and `look` is the app being open.
private struct Phone {
    var data = AppData()
    var date = brussels.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 7))!
    var uptime: TimeInterval = 5000
    var boot: String? = "A"
    var calendar = brussels

    var xp: Int { data.journey.xp }
    var clock: ClockReading { ClockReading(date: date, uptime: uptime, boot: boot) }

    /// With a routine of tasks this long.
    init(_ minutes: Int...) {
        data.tasks = minutes.map { RoutineTask(name: "Task \($0)", symbol: "star", minutes: $0) }
        data.running.cooldown = 0
    }

    mutating func change(_ edit: (inout AppData, Date) -> Void) {
        var copy = data
        edit(&copy, date)
        guard copy != data else { return }
        copy.earn(since: data, clock: clock, calendar: calendar)
        data = copy
    }
    mutating func look() {
        let calendar = calendar
        change { $0.refresh(now: $1, calendar: calendar) }
    }
    /// Real time goes by.
    mutating func wait(_ minutes: Double) {
        date += minutes * 60
        uptime += minutes * 60
        look()
    }
    /// Someone changes the date or time in iOS Settings.
    mutating func setClock(ahead minutes: Double) {
        date += minutes * 60
        look()
    }
    mutating func restart() {
        date += 60
        uptime = 30
        boot = UUID().uuidString
        look()
    }

    mutating func start() {
        let tasks = data.tasks(on: date, calendar: calendar)
        change { data, now in
            data.run = RoutineRun(tasks: tasks, cooldown: data.running.cooldown, now: now)
            data.morning.lastStart = now
        }
    }
    mutating func done() { if let id = data.run?.current.id { change { $0.run?.markDone(id, at: $1) } } }
    mutating func next() { if let id = data.run?.current.id { change { $0.run?.startNext(after: id, at: $1) } } }
    mutating func close() {
        let calendar = calendar
        change { $0.closeRun(at: $1, calendar: calendar) }
    }
    /// The whole routine, with this share of every task's time.
    mutating func routine(share: Double = 0.6) {
        start()
        while let run = data.run, !run.isOver {
            wait(Double(run.current.minutes) * share)
            done()
        }
        close()
    }

    @discardableResult mutating func add(_ title: String = "Call", repeats: Repeat = .never) -> UUID {
        let item = TodoItem(title: title, due: repeats == .never ? nil : date, repeats: repeats)
        change { data, _ in data.save(item) }
        return item.id
    }
    mutating func tick(_ id: UUID, _ done: Bool = true) {
        change { data, now in
            if let index = data.todos.firstIndex(where: { $0.id == id }) { data.todos[index].setDone(done, at: now) }
        }
    }
    mutating func drink(_ ml: Int) {
        let calendar = calendar
        change { $0.setWater(ml: ml, on: $1, calendar: calendar) }
    }
}

@Suite struct JourneyPayTests {
    @Test func aRoutinePaysForItsTasksForTheWholeAndForTheDay() {
        var phone = Phone(2, 5, 10)
        phone.routine()
        // 4 + 10 + 10 for the tasks, 10 for all of it, 2 for the first day.
        #expect(phone.xp == 36)
        #expect(phone.data.journey.earned(.tasks) == 24)
        #expect(phone.data.journey.earned(.routine) == 10)
        #expect(phone.data.journey.streak == 1)
    }

    @Test func halfOfItsTimeIsEnoughAndLessPaysAPart() {
        var half = Phone(10), quarter = Phone(10), all = Phone(10)
        half.routine(share: 0.5)
        quarter.routine(share: 0.25)
        all.routine(share: 0.99)
        #expect(half.data.journey.earned(.tasks) == 10)
        #expect(all.data.journey.earned(.tasks) == 10)
        #expect(quarter.data.journey.earned(.tasks) == 5)
    }

    @Test func aSecondTryPaysOnlyWhatWasMissing() {
        var phone = Phone(10)
        phone.routine(share: 0.1)
        #expect(phone.data.journey.earned(.tasks) == 2)
        phone.routine()
        #expect(phone.data.journey.earned(.tasks) == 10)
    }

    @Test func aTaskWhoseTimeRanOutCanStillBeConfirmed() {
        var phone = Phone(5, 5)
        phone.data.running.cooldown = 60
        phone.start()
        phone.wait(5.5)
        #expect(phone.data.run?.isResting == true)
        #expect(phone.xp == 0, "nobody may have been there")
        phone.done()
        #expect(phone.data.journey.earned(.tasks) == 10)
        #expect(phone.data.run?.isResting == true, "the cooldown goes on")
        // The last one has no cooldown after it.
        phone.wait(10)
        #expect(phone.data.run?.isOver == true)
        phone.done()
        #expect(phone.data.journey.earned(.tasks) == 20)
        #expect(phone.data.run?.finished.count == 2)
    }

    /// Opened in the cooldown after a task that came and went while the app was closed.
    @Test func aTaskThatRanOutWhileTheAppWasClosedCanBeConfirmed() {
        var phone = Phone(5, 5, 5)
        phone.data.running.cooldown = 60
        phone.start()
        phone.wait(11.5)
        #expect(phone.data.run?.index == 1 && phone.data.run?.isResting == true)
        phone.done()
        #expect(phone.data.journey.earned(.tasks) == 10)
    }

    @Test func aBedtimeRoutineMayCrossMidnight() {
        var phone = Phone(10, 10, 10)
        phone.date = brussels.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 23, minute: 50))!
        phone.routine(share: 0.9)
        #expect(phone.data.journey.earned(.routine) == 10)
    }

    @Test func aTaskThatStartedWhileTheAppWasClosedPaysInFull() {
        var phone = Phone(5, 5, 5)
        phone.data.running.cooldown = 60
        phone.start()
        // Closed for the first task, its cooldown and most of the second.
        phone.wait(9)
        phone.done()
        #expect(phone.data.journey.earned(.tasks) == 10)
    }

    @Test func aToDoPaysAfterTenMinutesAndARepeatingOneEveryDay() {
        var phone = Phone()
        let once = phone.add(), daily = phone.add("Plants", repeats: .daily)
        phone.wait(11)
        phone.tick(once)
        phone.tick(daily)
        #expect(phone.xp == 6)
        phone.wait(24 * 60)
        phone.tick(daily)
        #expect(phone.xp == 9)
    }

    @Test func whatWasThereBeforeTheUpdateCountsRightAway() {
        var phone = Phone()
        let old = TodoItem(title: "Old")
        phone.data.todos = [old]
        phone.tick(old.id)
        #expect(phone.xp == 3)
    }

    @Test func theWaterGoalPaysOnce() {
        var phone = Phone()
        phone.data.tasks = [RoutineTask(name: "Water", symbol: "drop", minutes: 2, kind: .water(bottleML: 500, goal: 4))]
        phone.drink(1500)
        #expect(phone.xp == 0)
        phone.drink(2000)
        #expect(phone.xp == 5)
    }

    @Test func daysInARowPayMoreUpToTen() {
        var phone = Phone(5), paid: [Int] = []
        for _ in 0..<7 {
            phone.routine()
            paid.append(phone.data.journey.earned(.streak))
            phone.wait(24 * 60 - 3)
        }
        #expect(paid == [2, 4, 6, 8, 10, 10, 10])
        phone.wait(24 * 60)
        phone.routine()
        #expect(phone.data.journey.streak == 1, "a day was missed")
    }

    @Test func daysWithoutTasksDontBreakTheRow() {
        var phone = Phone(5)
        // Monday to Friday. December 1st 2026 is a Tuesday.
        phone.data.tasks[0].weekdays = Set(2...6)
        for _ in 0..<7 {
            let begin = phone.date
            if !phone.data.tasks(on: phone.date, calendar: brussels).isEmpty { phone.routine() }
            phone.wait(24 * 60 - phone.date.timeIntervalSince(begin) / 60)
        }
        #expect(phone.data.journey.streak == 5)
    }

    @Test func itIsSavedWithTheRestAndOldFilesStillOpen() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = DataFile(url: folder.appending(path: "data.json"))
        var phone = Phone(5, 5, 5)
        phone.routine()
        let once = phone.add()
        phone.wait(11)
        phone.tick(once)
        try file.save(phone.data)
        let loaded = try #require(try file.load())
        #expect(loaded.journey.xp == phone.xp && phone.xp > 0)
        #expect(loaded.journey.earned(.tasks) == 30)

        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        json["journey"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: file.url)
        #expect(try file.load()?.journey.xp == 0)
    }
}

/// One test for every way to get XP without doing anything for it.
@Suite struct JourneyCheatTests {
    @Test func aHundredToDosTickedAtOncePayNothing() {
        var phone = Phone()
        for _ in 0..<100 { phone.tick(phone.add()) }
        #expect(phone.xp == 0)
    }

    @Test func aHundredToDosAfterTenMinutesPayForFive() {
        var phone = Phone()
        let ids = (0..<100).map { _ in phone.add() }
        phone.wait(11)
        for id in ids { phone.tick(id) }
        #expect(phone.xp == 15)
    }

    @Test func tickingTheSameToDoAgainPaysOnce() {
        var phone = Phone()
        let id = phone.add()
        phone.wait(11)
        for _ in 0..<50 {
            phone.tick(id)
            phone.tick(id, false)
        }
        #expect(phone.xp == 3)
        phone.wait(24 * 60)
        phone.tick(id)
        #expect(phone.xp == 3, "not on the next day either")
    }

    @Test func throwingAToDoAwayAndBringingItBackPaysNothingMore() {
        var phone = Phone()
        let id = phone.add()
        phone.wait(11)
        phone.tick(id)
        phone.change { $0.throwAway(id, at: $1) }
        phone.wait(20)
        phone.change { data, _ in data.restore(id) }
        phone.tick(id, false)
        phone.wait(20)
        phone.tick(id)
        #expect(phone.xp == 3)
    }

    @Test func aToDoThatArrivesDonePaysNothing() {
        var phone = Phone()
        phone.change { data, now in
            for index in 0..<10 {
                var item = TodoItem(title: "From Reminders \(index)")
                item.setDone(true, at: now)
                data.todos.append(item)
            }
        }
        phone.wait(20)
        #expect(phone.xp == 0)
    }

    @Test func makingItRepeatPaysOnceADay() {
        var phone = Phone()
        let id = phone.add(repeats: .daily)
        phone.wait(11)
        for _ in 0..<20 {
            phone.tick(id)
            phone.tick(id, false)
        }
        #expect(phone.xp == 3)
    }

    @Test func tickingItemsInAListPaysNothing() {
        var phone = Phone()
        var list = TodoList(name: "Shopping", entries: (0..<50).map { ListEntry(title: "\($0)") })
        let new = list
        phone.change { data, _ in data.save(new) }
        phone.wait(20)
        for index in list.entries.indices { list.entries[index].isDone = true }
        let ticked = list
        phone.change { data, _ in data.save(ticked) }
        #expect(phone.xp == 0)
    }

    @Test func aHundredTasksDoneAtOncePayNothing() {
        var phone = Phone()
        phone.data.tasks = (0..<100).map { RoutineTask(name: "\($0)", symbol: "star", minutes: 1) }
        phone.start()
        while phone.data.run?.isOver == false {
            phone.wait(1 / 60)
            phone.done()
        }
        #expect(phone.xp == 0)
    }

    @Test func aVeryShortRoutineOverAndOverPaysOnce() {
        var phone = Phone(1, 1, 1)
        for _ in 0..<30 { phone.routine() }
        #expect(phone.xp == 6 + 10 + 2)
    }

    @Test func newTasksAllDayStopAtTheLimit() {
        var phone = Phone()
        for _ in 0..<40 {
            phone.data.tasks = (0..<3).map { RoutineTask(name: "\($0)", symbol: "star", minutes: 5) }
            phone.routine()
        }
        #expect(phone.data.journey.earned(.tasks) == 60)
        #expect(phone.data.journey.earned(.routine) == 10)
    }

    @Test func skippingPaysNothing() {
        var phone = Phone(5, 5, 5)
        phone.start()
        for _ in 0..<3 {
            phone.wait(4)
            phone.next()
        }
        phone.done()
        #expect(phone.data.run?.isOver == true)
        #expect(phone.xp == 0)
    }

    @Test func aRoutineLeftAlonePaysNothing() {
        var phone = Phone(5, 5, 5)
        phone.start()
        phone.wait(60)
        phone.close()
        #expect(phone.xp == 0)
    }

    @Test func aPauseIsNotTimeForTheTask() {
        var phone = Phone(10)
        phone.start()
        phone.wait(1)
        phone.change { $0.run?.pause(at: $1) }
        phone.wait(30)
        phone.change { $0.run?.resume(at: $1) }
        phone.done()
        #expect(phone.data.journey.earned(.tasks) == 2)
    }

    @Test func movingTheClockDuringATaskPaysNothing() {
        var phone = Phone(10, 10, 10)
        phone.start()
        for _ in 0..<3 {
            phone.wait(0.1)
            phone.setClock(ahead: 9)
            phone.done()
        }
        #expect(phone.data.run?.isOver == true)
        #expect(phone.xp == 0)
    }

    /// The clock runs past two tasks at once, so the third one seems to have been going for a while.
    @Test func movingTheClockPastATaskPaysNothing() {
        var phone = Phone(10, 10, 10)
        phone.start()
        phone.wait(0.1)
        phone.setClock(ahead: 28)
        phone.done()
        #expect(phone.data.run?.finished.count == 1)
        #expect(phone.xp == 0)
    }

    /// Hours after the last change, so only the start of the task says how long it can have been going.
    @Test func movingTheClockAfterAQuietMorningPaysNothing() {
        var phone = Phone(10, 10, 10)
        phone.add()
        phone.date += 7200
        phone.uptime += 7200
        phone.start()
        phone.setClock(ahead: 9)
        phone.done()
        #expect(phone.data.run?.finished.count == 1)
        #expect(phone.xp == 0)
    }

    @Test func confirmingATaskAfterMovingTheClockPaysNothing() {
        var phone = Phone(10, 10)
        phone.data.running.cooldown = 60
        phone.start()
        phone.wait(0.1)
        phone.setClock(ahead: 10.2)
        #expect(phone.data.run?.isResting == true)
        phone.done()
        #expect(phone.data.run?.finished.count == 1)
        #expect(phone.xp == 0)
    }

    @Test func twoTasksAreNoWholeRoutine() {
        var phone = Phone(5, 5)
        phone.routine()
        #expect(phone.data.journey.earned(.tasks) == 20)
        #expect(phone.data.journey.earned(.routine) == 0)
    }

    @Test func movingTheClockMakesNoToDoOlder() {
        var phone = Phone()
        let id = phone.add()
        phone.setClock(ahead: 60)
        phone.tick(id)
        #expect(phone.xp == 0)
    }

    @Test func movingTheDateFourHundredTimesIsStillToday() {
        var phone = Phone(1, 1, 1)
        phone.data.tasks.append(RoutineTask(name: "Water", symbol: "drop", minutes: 1, kind: .water(bottleML: 500, goal: 1)))
        phone.routine()
        phone.drink(500)
        let before = phone.xp
        #expect(before > 0)
        for _ in 0..<400 {
            phone.setClock(ahead: 24 * 60)
            phone.routine()
            phone.drink(500)
        }
        #expect(phone.xp == before)
        #expect(phone.data.journey.streak == 1)
    }

    @Test func movingTheDateBackPaysNothing() {
        var phone = Phone(5, 5, 5)
        phone.routine()
        let before = phone.xp
        phone.setClock(ahead: -24 * 60)
        phone.routine()
        #expect(phone.xp == before)
    }

    @Test func anotherTimeZoneIsNoNewDay() {
        var phone = Phone(5, 5, 5)
        phone.routine()
        phone.wait(24 * 60)
        phone.routine()
        let before = phone.xp
        // It is still yesterday there.
        phone.calendar.timeZone = TimeZone(identifier: "Pacific/Pago_Pago")!
        phone.routine()
        #expect(phone.xp == before)
        phone.calendar.timeZone = TimeZone(identifier: "Europe/Brussels")!
        phone.routine()
        #expect(phone.xp == before)
    }

    @Test func fillingAndEmptyingTheGlassPaysOnce() {
        var phone = Phone()
        phone.data.tasks = [RoutineTask(name: "Water", symbol: "drop", minutes: 2, kind: .water(bottleML: 500, goal: 1))]
        for _ in 0..<20 {
            phone.drink(500)
            phone.drink(0)
        }
        #expect(phone.xp == 5)
    }

    /// Any order of closing, opening and saving keeps what was already paid today.
    @Test func closingTheAppDoesNotStartTheDayAgain() throws {
        var phone = Phone(5, 5, 5)
        phone.routine()
        let before = phone.xp
        phone.data = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(phone.data))
        phone.routine()
        #expect(phone.xp == before)
    }

    @Test func nothingTakesXPAway() {
        var phone = Phone(5, 5, 5)
        phone.routine()
        let id = phone.add()
        phone.wait(11)
        phone.tick(id)
        let before = phone.xp
        phone.tick(id, false)
        phone.change { data, _ in
            data.todos = []
            data.tasks = []
            data.water = [:]
        }
        #expect(phone.xp == before)
    }

    /// Everything at its limit, every day: it can't go faster than this.
    @Test func noDayPaysMoreThanAHundred() {
        var phone = Phone()
        for day in 1...12 {
            let before = phone.xp, begin = phone.date
            phone.data.tasks = (0..<20).map { RoutineTask(name: "\($0)", symbol: "star", minutes: 5) }
            phone.data.tasks.append(RoutineTask(name: "Water", symbol: "drop", minutes: 1, kind: .water(bottleML: 100, goal: 1)))
            let ids = (0..<20).map { _ in phone.add() }
            phone.routine()
            for id in ids { phone.tick(id) }
            phone.drink(100)
            #expect(phone.xp - before <= 100)
            if day >= 5 { #expect(phone.xp - before == 100) }
            phone.wait(24 * 60 - phone.date.timeIntervalSince(begin) / 60)
        }
        #expect(Journey.xp(toReach: 50) / 100 >= 218)
    }
}

/// People do odd things with their phone without meaning to cheat.
@Suite struct JourneyClockTests {
    @Test func switchingThePhoneOffEveryNightIsFine() {
        var phone = Phone(5, 5, 5)
        var last = 0
        for _ in 0..<5 {
            phone.routine()
            #expect(phone.xp > last)
            last = phone.xp
            phone.wait(12 * 60)
            phone.date += 11 * 3600
            phone.restart()
        }
        #expect(phone.data.journey.streak == 5)
    }

    /// The date was years ahead when the app was first used, and is right after the next start of the phone.
    @Test func aClockThatWasWrongDoesNotStopXPForGood() {
        var phone = Phone(5, 5, 5)
        phone.date += 700 * 86_400
        phone.routine()
        let before = phone.xp
        phone.date -= 699 * 86_400
        phone.restart()
        phone.routine()
        #expect(phone.xp > before)
    }

    @Test func withoutKnowingWhenThePhoneStartedTheDateIsTrusted() {
        var phone = Phone(5, 5, 5)
        phone.boot = nil
        phone.routine()
        let before = phone.xp
        phone.wait(24 * 60)
        phone.routine()
        #expect(phone.xp > before)
    }
}

@Suite struct LevelTests {
    @Test(arguments: [(1, 0), (2, 37), (5, 250), (10, 945), (20, 3610), (30, 7975), (40, 14040), (50, 21805)])
    func levelsCostMoreAndMore(level: Int, xp: Int) {
        #expect(Journey.xp(toReach: level) == xp)
        #expect(Journey.level(at: xp) == level)
        if xp > 0 { #expect(Journey.level(at: xp - 1) == level - 1) }
    }

    @Test(arguments: [(1, Stage.stardust), (4, .stardust), (5, .meteor), (10, .comet), (20, .brightComet), (30, .starShard), (40, .crystal), (49, .crystal), (50, .dawnCrystal)])
    func stagesBeginAtTheirLevel(level: Int, stage: Stage) { #expect(Stage(level: level) == stage) }

    @Test func thereIsNoLevelAfterFifty() {
        #expect(Journey.level(at: 1_000_000) == 50)
        #expect(Journey(xp: 1_000_000).fraction == 1)
    }

    @Test func theWayToTheNextLevelIsAFraction() {
        let journey = Journey(xp: 37 + 27)
        #expect(journey.level == 2)
        #expect(journey.xpInLevel == 27 && journey.xpForLevel == 54)
        #expect(journey.fraction == 0.5)
    }

    /// Level 50 is at 21,805 XP. After that every 1,900 make a small crystal, and twelve of them a sun.
    @Test(arguments: [(21_804, 0, 0), (21_805, 0, 0), (23_705, 0, 1), (44_604, 0, 11), (44_605, 1, 0), (76_905, 2, 5)])
    func afterFiftyRaysBecomeSuns(xp: Int, suns: Int, rays: Int) {
        let journey = Journey(xp: xp)
        #expect(journey.suns == suns && journey.rays == rays)
    }

    /// Five tasks on six days a week, a few to-dos and enough water on most days: about a year.
    @Test func levelFiftyTakesAboutAYear() {
        var phone = Phone(2, 5, 10, 5, 12), days = 0
        phone.data.tasks[0].kind = .water(bottleML: 500, goal: 4)
        while phone.data.journey.level < 50, days < 600 {
            let begin = phone.date
            let ids = (0..<(1 + days % 4)).map { _ in phone.add() }
            if days % 7 != 6 { phone.routine(share: days % 5 == 0 ? 0.4 : 0.8) }
            for id in ids { phone.tick(id) }
            if days % 3 != 0 { phone.drink(2000) }
            // Old ones would only make the test slow.
            phone.data.todos = []
            days += 1
            phone.wait(24 * 60 - phone.date.timeIntervalSince(begin) / 60)
        }
        #expect((300...420).contains(days), "\(days) days")
    }
}
