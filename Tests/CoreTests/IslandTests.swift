import Foundation
import Testing
@testable import DawnlineCore

@Suite struct IslandTests {
    let now = Date(timeIntervalSince1970: 1_798_000_000)
    let calendar = Calendar(identifier: .gregorian)
    private func later(_ seconds: Double) -> Date { now.addingTimeInterval(seconds) }
    private let shower = RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10), dress = RoutineTask(name: "Get dressed", symbol: "tshirt.fill", minutes: 5)
    private let water = RoutineTask(name: "Drink water", symbol: "drop.fill", minutes: 2, kind: .water(bottleML: 500, goal: 4))

    private func running() -> AppData {
        var data = AppData(tasks: [water, shower, dress])
        data.run = RoutineRun(tasks: data.tasks, cooldown: 60, now: now)
        return data
    }
    private func shown(_ data: AppData, at time: Date, timers: Bool = true, left: Bool = false) -> Island? {
        var data = data
        data.live = LiveSettings(showsTimers: timers, showsLeft: left)
        return data.island(at: time, calendar: calendar)
    }

    @Test func aTaskAndAllThatFollowsByTheClock() throws {
        let island = try #require(shown(running(), at: later(5)))
        #expect(island.kind == .task && island.before == 0)
        #expect(island.now == .init(name: "Drink water", symbol: "drop.fill", isWater: true, start: now, end: later(120)))
        #expect(island.later.map(\.name) == ["Shower", "Get dressed"])
        #expect(island.later.map(\.start) == [later(180), later(840)] && island.later.map(\.end) == [later(780), later(1140)])
        #expect(island.outdated == later(120), "from then on it can't say what is going on")
        #expect(island.end == later(1140) && island.remaining == 120)
    }

    @Test func itOnlyChangesWhenTheRoutineDoes() {
        let data = running()
        #expect(shown(data, at: later(5)) == shown(data, at: later(100)))
        var more = data
        more.run?.addMinute(to: water.id, at: later(20))
        #expect(shown(more, at: later(21)) != shown(data, at: later(21)))
    }

    @Test func theCooldownAndTheNextTask() throws {
        var data = running()
        data.run?.markDone(water.id, at: later(40))
        let rest = try #require(shown(data, at: later(41)))
        #expect(rest.kind == .cooldown && rest.now.name == "Cooldown" && rest.now.end == later(100))
        #expect(rest.before == 1 && rest.later.first?.name == "Shower" && rest.later.first?.start == later(100))
        data.run?.catchUp(to: later(101))
        let next = try #require(shown(data, at: later(101)))
        #expect(next.kind == .task && next.now.name == "Shower" && next.before == 1)
    }

    @Test func aPauseStandsStill() throws {
        var data = running()
        data.run?.pause(at: later(30))
        let island = try #require(shown(data, at: later(500)))
        #expect(island.kind == .paused(since: later(30)) && island.now.name == "Drink water")
        #expect(island.remaining == 90 && island.outdated == nil)
    }

    @Test func theEndIsShownForAMoment() throws {
        var data = running()
        data.run?.markDone(water.id, at: later(40))
        data.run?.catchUp(to: later(5000))
        let ended = try #require(data.run?.endedAt)
        let over = try #require(shown(data, at: ended.addingTimeInterval(10)))
        #expect(over.kind == .finished(1, of: 3) && over.now.end == ended.addingTimeInterval(300) && over.outdated == nil)
        #expect(shown(data, at: ended.addingTimeInterval(301)) == nil)
    }

    @Test func nothingOnceItIsOver() {
        var data = running()
        data.run?.catchUp(to: later(5000))
        #expect(shown(data, at: data.run?.endedAt ?? now) == nil, "nothing was done, so there is no good news")
        #expect(shown(data, at: later(5000)) == nil)
        #expect(shown(running(), at: later(5), timers: false) == nil)
        #expect(shown(AppData(), at: now, left: true) == nil)
    }

    @Test func quickTasksTheFirstToEndInFront() throws {
        var data = AppData()
        data.save(QuickTask(name: "Laundry", minutes: 30, now: now))
        data.save(QuickTask(name: "Pizza", minutes: 5, now: now))
        data.save(QuickTask(name: "Tea", minutes: 1, now: now))
        let island = try #require(shown(data, at: later(90)))
        #expect(island.kind == .quick && island.now.name == "Pizza" && island.later.map(\.name) == ["Laundry"], "the tea is over")
        #expect(island.outdated == later(300) && island.end == later(1800))
        #expect(shown(data, at: later(4000)) == nil)
    }

    @Test func aTimeThatIsTaken() throws {
        var data = AppData(tasks: [shower])
        data.startTrack(of: shower.id, now: now)
        let going = try #require(shown(data, at: later(60)))
        #expect(going.kind == .tracking(usual: 600) && going.now.start == now && going.outdated == nil)
        data.finishTrack(now: later(452))
        let done = try #require(shown(data, at: later(900)))
        #expect(done.kind == .tracked(usual: 600) && done.now.end == later(452))
        // A routine goes first.
        data.run = RoutineRun(tasks: data.tasks, now: later(900))
        #expect(shown(data, at: later(901))?.kind == .task)
    }

    @Test func whatIsStillOpenToday() throws {
        let today = calendar.startOfDay(for: now), folder = TodoFolder(name: "Work", symbol: "briefcase.fill", tint: .blue)
        func day(_ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: today)! }
        var data = AppData()
        data.folders = [folder]
        var done = TodoItem(title: "Done", due: today)
        done.setDone(true, at: now)
        var old = TodoItem(title: "Done long ago")
        old.setDone(true, at: day(-3))
        var inFolder = TodoItem(title: "Due in a folder", due: today), someday = TodoItem(title: "Someday, in a folder")
        inFolder.folderID = folder.id
        someday.folderID = folder.id
        data.todos = [done, old, TodoItem(title: "Late", symbol: "phone.fill", due: day(-1)), TodoItem(title: "No date"), TodoItem(title: "Tomorrow", due: day(1)), inFolder, someday]
        data.lists = [TodoList(name: "Groceries", symbol: "cart.fill", tint: .green, entries: [ListEntry(title: "Eggs")])]
        let left = try #require(shown(data, at: now, left: true))
        #expect(left.kind == .left(3, done: 1))
        #expect(left.now.name == "Late" && left.now.symbol == "phone.fill" && left.outdated == day(1))
        #expect(shown(data, at: now) == nil, "only for those who want it")
        // A timer goes first.
        data.save(QuickTask(name: "Tea", minutes: 3, now: now))
        #expect(shown(data, at: now, left: true)?.kind == .quick)
        for index in data.todos.indices { data.todos[index].setDone(true, at: now) }
        #expect(shown(data, at: later(400), left: true) == nil, "nothing is left")
    }

    @Test func theButtonsOfARoutine() {
        var data = running()
        data.press(.pause, at: later(30))
        #expect(data.run?.isPaused == true)
        data.press(.resume, at: later(90))
        #expect(data.run?.isPaused == false && data.run?.endsAt == later(180))
        data.press(.done, at: later(100))
        #expect(data.run?.finished == [water.id] && data.run?.isResting == true)
        data.press(.next, at: later(110))
        #expect(data.run?.current.id == shower.id && data.run?.isResting == false)
        // Pressed two tasks later, on an old island: it counts for what goes on by then.
        data.press(.done, at: later(110 + 600 + 60 + 5))
        #expect(data.run?.finished == [water.id, dress.id])
        #expect(data.run?.isOver == true, "that was the last one")
        data.press(.done, at: later(2000))
        #expect(data.run?.finished == [water.id, dress.id], "nothing is left to press")
    }

    /// The Lock Screen still says "Drink water, 0:00", but the shower is already running.
    @Test func aLateDoneCountsForTheTaskItShows() throws {
        var data = running()
        let old = try #require(shown(data, at: later(5)))
        #expect(old.subject == water.id)
        data.press(.done, on: old.subject, at: later(200))
        #expect(data.run?.finished == [water.id] && data.run?.current.id == shower.id && data.run?.isResting == false, "the shower goes on")
        data.press(.done, on: old.subject, at: later(201))
        #expect(data.run?.finished == [water.id])
        // Once it says "Your routine", Done is for what goes on.
        #expect(IslandFace(old, isOutdated: true).subject == nil && IslandFace(old).subject == water.id)
        data.press(.done, at: later(210))
        #expect(data.run?.finished == [water.id, shower.id] && data.run?.isResting == true)
    }

    @Test func startNowNeverSkipsATask() throws {
        var data = running()
        data.press(.done, at: later(40))
        let rest = try #require(shown(data, at: later(41)))
        // The cooldown was over ten seconds ago, and the shower began by itself.
        data.press(.next, on: rest.subject, at: later(110))
        #expect(data.run?.current.id == shower.id && data.run?.isResting == false)
        data.press(.next, at: later(111))
        #expect(data.run?.current.id == shower.id && data.run?.isResting == false)
    }

    @Test func aSkippedTaskIsNotDoneLater() {
        var data = running()
        data.run?.startNext(after: water.id, at: later(10))
        #expect(data.run?.current.id == shower.id)
        data.press(.done, on: water.id, at: later(20))
        #expect(data.run?.finished == [], "it never ran to its end")
    }

    @Test func doneInACooldownIsForTheTaskBefore() {
        var data = running()
        data.press(.done, at: later(130))
        #expect(data.run?.finished == [water.id] && data.run?.isResting == true && data.run?.endsAt == later(180), "its time ran out ten seconds ago")
        // Once more changes nothing.
        data.press(.done, at: later(135))
        #expect(data.run?.finished == [water.id] && data.run?.isResting == true)
    }

    @Test func theButtonsOfAQuickTask() {
        var data = AppData()
        let pizza = QuickTask(name: "Pizza", minutes: 5, now: now), tea = QuickTask(name: "Tea", minutes: 20, now: now)
        data.save(pizza)
        data.save(tea)
        // Its time is up, and the tea would be next: the buttons are still for the pizza.
        data.press(.more, on: pizza.id, at: later(330))
        #expect(data.quick.first { $0.id == pizza.id }?.end == later(630))
        #expect(data.quick.first { $0.id == tea.id }?.end == later(1200))
        data.press(.done, on: pizza.id, at: later(340))
        #expect(data.quick.map(\.id) == [tea.id])
        #expect(data.quickHistory(at: later(341)).map(\.isDone) == [true])
    }

    @Test func theButtonsOfATrackedTime() {
        var data = AppData(tasks: [shower])
        data.startTrack(of: shower.id, now: now)
        data.press(.done, at: later(452))
        #expect(data.track?.isDone == true)
        data.press(.use, at: later(500))
        #expect(data.track == nil && data.tasks[0].length == 452)
        data.startTrack(of: shower.id, now: later(600))
        data.press(.done, at: later(700))
        data.press(.keep, at: later(701))
        #expect(data.track == nil && data.tasks[0].length == 452)
    }

    @Test func whatIsChosenIsKept() throws {
        var data = AppData()
        #expect(data.live == LiveSettings(showsTimers: true, showsLeft: false), "the number of open tasks only for those who ask for it")
        data.live = LiveSettings(showsTimers: false, showsLeft: true)
        #expect(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data)).live == data.live)
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        #expect(old.removeValue(forKey: "live") != nil)
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old)).live == LiveSettings(), "a file from before 2.7.0")
    }

    @Test func itFitsIntoFourKilobytes() throws {
        let long = String(repeating: "A very long name ", count: 30)
        var data = AppData(tasks: (0..<60).map { RoutineTask(name: "\(long)\($0)", symbol: "figure.strengthtraining.traditional", minutes: 180) })
        data.run = RoutineRun(tasks: data.tasks, cooldown: 60, now: now)
        let island = try #require(shown(data, at: now)), size = try JSONEncoder().encode(island).count
        #expect(island.later.count == Island.most && island.now.name.count == 40)
        #expect(size < 2500, "\(size) of 4096 bytes")
        #expect(try JSONDecoder().decode(Island.self, from: JSONEncoder().encode(island)) == island)
    }

    /// The theme goes along, and an island that an earlier version left there can still be read.
    @Test func theLinesHaveOnlyOneColour() throws {
        let calendar = Calendar(identifier: .gregorian), now = Date(timeIntervalSinceReferenceDate: 820_000_000)
        var data = AppData()
        data.save(QuickTask(name: "Tea", minutes: 5, now: now))
        let usual = try #require(data.island(at: now, calendar: calendar))
        #expect(usual.ink == nil && IslandFace(usual).ink == nil)
        data.look = .ink
        data.inkTone = .gold
        let gold = try #require(data.island(at: now, calendar: calendar))
        #expect(IslandFace(gold).ink == .gold && gold != usual)
        #expect(try JSONDecoder().decode(Island.self, from: JSONEncoder().encode(gold)) == gold)
        #expect(try !String(decoding: JSONEncoder().encode(usual), as: UTF8.self).contains("ink"))
        // The choice is saved, and one that only a later version knows does not break the file.
        #expect(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data)).inkTone == .gold)
        let later = String(decoding: try JSONEncoder().encode(data), as: UTF8.self).replacingOccurrences(of: "\"gold\"", with: "\"copper\"")
        #expect(try JSONDecoder().decode(AppData.self, from: Data(later.utf8)).inkTone == .white)
    }
}
