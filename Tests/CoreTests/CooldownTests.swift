import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()
private let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 7))!
private func after(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

/// Every task can have a cooldown of its own after it.
@Suite struct CooldownTests {
    private func task(_ name: String, _ minutes: Int, then cooldown: Int? = nil) -> RoutineTask {
        var task = RoutineTask(name: name, symbol: "sun.max.fill", minutes: minutes)
        task.cooldown = cooldown
        return task
    }

    /// 1, 2, 3 and 4 minutes: ten seconds after the first, the usual minute after the second, none after the third.
    private var tasks: [RoutineTask] { [task("Kittens", 1, then: 10), task("Face", 2), task("Skin", 3, then: 0), task("Bed", 4, then: 300)] }

    @Test func eachGapHasItsOwnLength() throws {
        let tasks = tasks
        var run = try #require(RoutineRun(tasks: tasks, cooldown: 60, now: start))
        #expect(run.upcoming.map(\.start) == [after(70), after(250), after(430)])
        #expect(run.expectedEnd == after(670), "nothing comes after the last one")

        run.markDone(tasks[0].id, at: after(30))
        #expect(run.isResting && run.endsAt == after(40), "ten seconds")
        run.catchUp(to: after(40))
        #expect(run.current.name == "Face" && !run.isResting)
        run.catchUp(to: after(160))
        #expect(run.isResting && run.endsAt == after(220), "the usual minute")
        run.catchUp(to: after(220))
        run.catchUp(to: after(400))
        #expect(run.current.name == "Bed" && !run.isResting, "none, so it starts at once")
        #expect(run.startedAt == after(400))
        run.catchUp(to: after(640))
        #expect(run.isOver)
    }

    @Test func theLengthOfARoutineCountsThem() {
        var data = AppData(tasks: tasks)
        data.running.cooldown = 60
        #expect(data.duration(of: data.tasks) == 670)
        #expect(data.duration(of: [data.tasks[3]]) == 240)
        #expect(data.duration(of: Array(data.tasks.reversed())) == 600 + 300 + 0 + 60, "each one goes where its task goes")
        #expect(data.duration(of: []) == 0)
        #expect(data.tasks.map { data.cooldown(after: $0) } == [10, 60, 0, 300])
    }

    @Test func oneCanBeChangedWhileTheRoutineRuns() throws {
        var data = AppData(tasks: tasks)
        data.running.cooldown = 60
        data.run = RoutineRun(tasks: data.tasks, cooldown: 60, now: start)
        data.setCooldown(120, after: data.tasks[0].id)
        #expect(data.tasks[0].cooldown == 120)
        data.run?.markDone(data.tasks[0].id, at: after(30))
        #expect(data.run?.endsAt == after(150))
        // It is running already, so it goes on as it is.
        data.setCooldown(10, after: data.tasks[0].id)
        #expect(data.run?.endsAt == after(150))
        data.setCooldown(-5, after: data.tasks[1].id)
        #expect(data.tasks[1].cooldown == 0)
        data.setCooldown(30, after: UUID())
        #expect(data.tasks.map(\.cooldown) == [10, 0, 0, 300], "a task that is gone changes nothing")
    }

    @Test func allOfARoutineCanBeSetAtOnce() {
        let work = RoutineProfile(name: "Work", symbol: "briefcase.fill")
        var data = AppData(tasks: tasks)
        data.running.cooldown = 60
        data.save(work)
        for name in ["Mail", "Plan"] {
            var new = task(name, 5)
            new.profileID = work.id
            data.tasks.append(new)
        }
        #expect(data.commonCooldown(in: RoutineProfile.mainID) == nil, "they differ")
        #expect(data.commonCooldown(in: work.id) == 60)
        data.setCooldowns(20, in: work.id)
        #expect(data.commonCooldown(in: work.id) == 20)
        #expect(data.tasks.prefix(4).map(\.cooldown) == [10, nil, 0, 300], "the other routine stays as it is")
        #expect(data.cooldownForNewTask(in: work.id) == 20)
        #expect(data.cooldownForNewTask(in: RoutineProfile.mainID) == nil)

        // The one in the settings is for every routine.
        data.setCooldown(45)
        #expect(data.tasks.allSatisfy { data.cooldown(after: $0) == 45 })
        #expect(data.commonCooldown(in: work.id) == 45 && data.commonCooldown(in: RoutineProfile.mainID) == 45)
        #expect(data.commonCooldown == 45)
        data.setCooldown(0, after: data.tasks[0].id)
        #expect(data.commonCooldown == nil)
    }

    /// Only what lies between two tasks counts, not what the last one still remembers.
    @Test func theLastOneDoesNotCount() {
        var data = AppData(tasks: [task("One", 1, then: 60), task("Two", 1, then: 300)])
        #expect(data.commonCooldown(in: RoutineProfile.mainID) == 60)
        data.tasks.removeLast()
        data.running.cooldown = 120
        #expect(data.commonCooldown(in: RoutineProfile.mainID) == 120, "with nothing to compare, the usual one")
        data.tasks = []
        #expect(data.commonCooldown(in: RoutineProfile.mainID) == 120)
    }

    @Test func notificationsNameTheRightTime() {
        var data = AppData(tasks: tasks)
        data.run = RoutineRun(tasks: data.tasks, cooldown: 60, now: start)
        let plan = NotificationPlan.make(for: data, now: after(1), calendar: calendar).filter { $0.id.hasPrefix(NotificationPlan.runPrefix) }
        #expect(plan.filter { $0.id.hasSuffix(".over") }.map(\.body) == ["Face starts in 10 sec.", "Skin starts in 1 min."])
        #expect(plan.filter { $0.id.hasSuffix(".over") }.map(\.trigger) == [.at(after(60)), .at(after(190))])
        #expect(plan.last?.trigger == .at(after(670)))
    }

    @Test func aPackTakesThemAlong() throws {
        var data = AppData(tasks: tasks)
        data.running.cooldown = 90
        let own = OwnPack(name: "Strong start", profiles: [RoutineProfile.mainID])
        let pack = try #require(data.pack(own))
        #expect(pack.routines[0].tasks.map(\.cooldown) == [10, 90, 0, 300], "as the maker has them, the usual one too")
        let opened = try Pack(fileData: pack.fileData())
        #expect(opened.routines[0].tasks.map(\.cooldown) == [10, 90, 0, 300])
        var other = AppData()
        other.add(opened, routines: [0], to: .tasks(of: RoutineProfile.mainID, replacing: false))
        #expect(other.tasks.map(\.cooldown) == [10, 90, 0, 300])

        // A file from an earlier version has none, and a strange one can say anything.
        var json = try #require(try JSONSerialization.jsonObject(with: pack.fileData()) as? [String: Any])
        var routines = try #require(json["routines"] as? [[String: Any]])
        var inside = try #require(routines[0]["tasks"] as? [[String: Any]])
        inside[0]["cooldown"] = nil
        inside[1]["cooldown"] = -40
        inside[2]["cooldown"] = 999_999
        routines[0]["tasks"] = inside
        json["routines"] = routines
        #expect(try Pack(fileData: JSONSerialization.data(withJSONObject: json)).routines[0].tasks.map(\.cooldown) == [nil, 0, 3600, 300])
    }

    @Test func oldFilesOpenWithTheUsualOne() throws {
        let data = AppData(tasks: tasks)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        var saved = try #require(json["tasks"] as? [[String: Any]])
        for index in saved.indices { saved[index]["cooldown"] = nil }
        json["tasks"] = saved
        let old = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.tasks.allSatisfy { $0.cooldown == nil && old.cooldown(after: $0) == 60 })
        #expect(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data)).tasks.map(\.cooldown) == [10, nil, 0, 300])
    }

    @Test func aCopiedRoutineKeepsItsCooldowns() {
        var data = AppData(tasks: tasks)
        let work = RoutineProfile(name: "Work", symbol: "briefcase.fill")
        data.save(work)
        data.copyTasks(from: RoutineProfile.mainID, to: work.id)
        #expect(data.tasks(in: work.id).map(\.cooldown) == [10, nil, 0, 300])
    }

    @Test func whatComesFromElsewhereGoesAlong() {
        var data = AppData(tasks: tasks)
        data.setCooldowns(300, in: RoutineProfile.mainID)
        data.add(RoutinePreset.all[0], replacing: false)
        #expect(data.commonCooldown(in: RoutineProfile.mainID) == 300)
        _ = VaultSync.merge(.init(tasks: nil, routine: "- Read (5 min)\n"), into: &data, now: .now, calendar: .current)
        #expect(data.tasks.contains { $0.name == "Read" && $0.cooldown == 300 })
        // In place of the others, it brings the usual ones.
        data.add(RoutinePreset.all[0], replacing: true)
        #expect(data.tasks.allSatisfy { $0.cooldown == nil })
    }

    @Test(arguments: [(10, "10 sec"), (45, "45 sec"), (60, "1 min"), (90, "1 min 30 sec"), (600, "10 min"), (3600, "60 min")])
    func saysHowLong(seconds: Int, text: String) { #expect(RunSettings.text(seconds) == text) }

    @Test func theChoicesHoldWhatIsSet() {
        let usual = RunSettings.choices()
        #expect(usual.starts(with: [10, 20, 30]) && usual.contains(60) && usual.contains(300) && usual.contains(1800))
        #expect(usual == usual.sorted() && !usual.contains(0))
        // Nine minutes could be chosen in an earlier version.
        #expect(RunSettings.choices(with: 540).contains(540) && RunSettings.choices(with: 540).count == usual.count + 1)
        #expect(RunSettings.choices(with: 60) == usual)
        #expect(RunSettings.choices(with: 0) == usual)
    }
}
