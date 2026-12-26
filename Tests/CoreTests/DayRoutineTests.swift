import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()

/// December 2026. The 23rd is a Wednesday.
private func at(_ hour: Int, _ minute: Int = 0, day: Int = 23) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private func task(_ name: String, in routine: UUID? = nil, weekdays: Set<Int> = RoutineTask.everyDay) -> RoutineTask {
    var task = RoutineTask(name: name, symbol: "s", minutes: 5, weekdays: weekdays)
    task.profileID = routine
    return task
}

/// A morning at 7:00, a gym without a time unless it is given one, and an evening at 21:00.
private func sample(gym: Int? = nil) -> (data: AppData, gym: UUID, evening: UUID) {
    var data = AppData(tasks: [task("Stretch"), task("Shower")])
    data.morning = MorningSettings(minutes: 7 * 60, reminds: true)
    let evening = DayRoutine(name: "Evening", minutes: 21 * 60), sport = DayRoutine(name: "Gym", minutes: gym)
    data.save(evening)
    data.save(sport)
    data.tasks += [task("Read", in: evening.id), task("Weights", in: sport.id), task("Tea", in: evening.id)]
    return (data, sport.id, evening.id)
}

private let main = RoutineProfile.mainID

@Suite struct DayRoutineTests {
    private func done(_ data: inout AppData, _ id: UUID, at now: Date) { data.routineResults.append(data.finishedForToday(id, at: now, calendar: calendar)) }
    private func now(_ data: AppData, _ date: Date) -> UUID { data.routineForNow(at: date, calendar: calendar).id }

    @Test func oneRoutineIsWhatItAlwaysWas() throws {
        var data = AppData(tasks: [task("Stretch")])
        #expect(data.routines(in: main).map(\.id) == [main])
        #expect(!data.hasSeveralRoutines(in: main))
        #expect(data.routines(in: main)[0].minutes == nil, "no start time yet")
        data.morning = MorningSettings(minutes: 21 * 60, reminds: true)
        #expect(data.routines(in: main)[0].name == "Evening", "it goes by its time until it gets a name")
        // A file from before there were several.
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        json["moreRoutines"] = nil
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: json)) == data)
    }

    @Test func eachHasItsOwnTasksInTheOrderOfTheDay() {
        let (data, gym, evening) = sample(gym: 17 * 60)
        #expect(data.routines(in: main).map(\.name) == ["Morning", "Gym", "Evening"])
        #expect(data.tasks(in: evening).map(\.name) == ["Read", "Tea"])
        #expect(data.tasks(in: gym, on: at(9), calendar: calendar).map(\.name) == ["Weights"])
        #expect(data.tasks(on: at(9), calendar: calendar).map(\.name) == ["Stretch", "Shower", "Weights", "Read", "Tea"])
        let (free, _, _) = sample()
        #expect(free.routines(in: main).map(\.name) == ["Morning", "Evening", "Gym"], "without a time it stays where it was made")
    }

    @Test func theOneThatFitsTheTimeIsShown() {
        var (data, gym, evening) = sample(gym: 17 * 60)
        #expect(now(data, at(5)) == main)
        #expect(now(data, at(8)) == main)
        #expect(now(data, at(15, 59)) == main, "a late start is still possible")
        #expect(now(data, at(16)) == gym, "an hour before")
        #expect(now(data, at(20)) == evening)
        done(&data, main, at: at(8))
        #expect(now(data, at(8, 30)) == main, "a finished one stays until the next one's time comes")
        #expect(now(data, at(16)) == gym)
        done(&data, gym, at: at(18))
        #expect(now(data, at(18, 30)) == gym)
        done(&data, evening, at: at(21, 30))
        #expect(now(data, at(22)) == evening)
        #expect(now(data, at(8, day: 24)) == main, "a new day")
    }

    @Test func oneWithoutATimeComesAfterWhatIsDone() {
        var (data, gym, evening) = sample()
        #expect(now(data, at(8)) == main)
        done(&data, main, at: at(8))
        #expect(now(data, at(9)) == gym)
        #expect(now(data, at(20, 30)) == evening, "the one whose time it is goes first")
        done(&data, evening, at: at(21))
        #expect(now(data, at(21, 30)) == gym)
    }

    @Test func oneWithoutTasksTodayIsPassedOver() {
        var (data, gym, _) = sample(gym: 17 * 60)
        data.tasks[3].weekdays = [2]
        #expect(now(data, at(17)) == main, "no weights on a Wednesday")
        #expect(now(data, at(17, day: 28)) == gym, "on a Monday")
        #expect(data.routineAfter(main, at: at(8), calendar: calendar)?.name == "Evening")
        data.tasks = []
        #expect(now(data, at(17)) == main)
    }

    @Test func eachIsDoneOnItsOwn() {
        var (data, _, evening) = sample()
        data.run = RoutineRun(tasks: data.tasks(in: evening), now: at(21))
        data.noteStart(of: evening, at: at(21))
        #expect(data.run?.routine == evening)
        #expect(data.lastStart == at(21))
        for task in data.tasks(in: evening) {
            data.run?.markDone(task.id, at: at(21, 2))
            data.run?.startNext(after: task.id, at: at(21, 2))
        }
        data.closeRun(at: at(21, 5), calendar: calendar)
        #expect(data.routineResult(of: evening, on: at(22), calendar: calendar)?.isComplete == true)
        #expect(data.routineResult(of: evening, on: at(22), calendar: calendar)?.wasEvening == true)
        #expect(data.routineResult(of: main, on: at(22), calendar: calendar) == nil)
        #expect(data.morning.lastStart == nil, "the morning was not started")
    }

    @Test func openingStartsTheOneWhoseTimeItIs() {
        var (data, _, evening) = sample()
        data.morning.startsOnOpen = true
        #expect(data.startsOnOpening(at: at(7, 10), calendar: calendar))
        data.noteStart(of: main, at: at(7, 10))
        #expect(!data.startsOnOpening(at: at(7, 20), calendar: calendar))
        #expect(data.startsOnOpening(at: at(21), calendar: calendar))
        #expect(now(data, at(21)) == evening)
        data.noteStart(of: evening, at: at(21))
        #expect(!data.startsOnOpening(at: at(21, 5), calendar: calendar))
    }

    // MARK: Notifications

    private func starts(_ data: AppData, _ date: Date) -> [PlannedNotification] {
        NotificationPlan.make(for: data, now: date, calendar: calendar).filter { $0.id.hasPrefix(NotificationPlan.morningPrefix) }
    }

    @Test func eachIsAnnounced() {
        var (data, gym, evening) = sample(gym: 17 * 60)
        let plan = starts(data, at(6))
        #expect(plan.count == 21)
        #expect(Set(plan.map(\.id)).count == 21)
        #expect(Set(plan.map(\.title)) == ["Morning routine is starting", "Gym routine is starting", "Evening routine is starting"])
        #expect(plan.contains { $0.trigger == .weekly(weekday: 4, hour: 21, minute: 0) && NotificationPlan.routine(in: $0.id) == evening && $0.body.hasPrefix("Read is first.") })
        #expect(plan.contains { $0.trigger == .weekly(weekday: 4, hour: 7, minute: 0) && NotificationPlan.routine(in: $0.id) == nil })
        // Without a general start time, one with a time of its own still comes.
        data.morning.reminds = false
        #expect(Set(starts(data, at(6)).map { NotificationPlan.routine(in: $0.id) }) == [gym, evening])
    }

    @Test func startingOneEarlyLeavesTheOthers() {
        var (data, _, evening) = sample()
        data.noteStart(of: evening, at: at(20))
        let today = starts(data, at(20, 1)).filter { if case .at(let date) = $0.trigger { calendar.isDate(date, inSameDayAs: at(20)) } else { false } }
        #expect(today.isEmpty, "it is going already")
        #expect(starts(data, at(20, 1)).contains { $0.trigger == .at(at(21, day: 30)) })
        data.noteStart(of: main, at: at(6))
        data.morning.lastAnswer = nil
        #expect(starts(data, at(6, 30)).contains { $0.trigger == .at(at(7, day: 30)) })
    }

    @Test func theyComeAgainForEach() {
        var (data, _, evening) = sample()
        data.morning.repeats = true
        let plan = starts(data, at(7, 1)).filter { $0.title.hasSuffix("is waiting") }
        #expect(plan.contains { $0.trigger == .at(at(7, 2)) && $0.title == "Morning routine is waiting" })
        #expect(plan.contains { $0.trigger == .at(at(21, 2)) && NotificationPlan.routine(in: $0.id) == evening })
        let isNew = data.answerMorning(at: at(7, 5), calendar: calendar)
        #expect(isNew)
        #expect(!starts(data, at(7, 6)).contains { $0.trigger == .at(at(7, 8)) })
        #expect(starts(data, at(7, 6)).contains { $0.trigger == .at(at(21, 2)) }, "opening the app in the morning says nothing about the evening")
    }

    @Test func neverMoreThanIOSKeeps() {
        var data = AppData(tasks: [task("Stretch")])
        data.morning = MorningSettings(minutes: 7 * 60, reminds: true, repeats: true)
        for number in 1...12 {
            let routine = DayRoutine(name: "R\(number)", minutes: 480 + number * 30)
            data.save(routine)
            data.tasks.append(task("Task \(number)", in: routine.id))
        }
        let plan = NotificationPlan.make(for: data, now: at(6), calendar: calendar)
        #expect(plan.count == NotificationPlan.limit)
        for routine in data.moreRoutines { #expect(plan.contains { NotificationPlan.routine(in: $0.id) == routine.id }, "all of today's are there") }
    }

    @Test func calendarShowsEach() {
        var (data, _, evening) = sample()
        data.events.addsRoutine = true
        let events = data.eventsForCalendar(now: at(6), calendar: calendar, within: DateInterval(start: at(0), end: at(23, 59)))
        #expect(events.prefix(2).map(\.title) == ["Morning routine", "Evening routine"])
        #expect(Set(events.map(\.link)).count == events.count)
        #expect(events[0].link == "dawnline://routine/2026-12-23", "the same link as before, so the event stays")
        #expect(events[1].link.hasSuffix(evening.uuidString))
    }

    @Test func gettingUpIsAboutTheFirstOne() {
        var (data, _, evening) = sample()
        #expect(data.upNotice(at: at(6, 50), calendar: calendar)?.body.contains("Stretch is first, 11 min") == true)
        data.noteStart(of: evening, at: at(0, 30))
        #expect(data.upNotice(at: at(6, 50), calendar: calendar) != nil)
        data.noteStart(of: main, at: at(6, 40))
        #expect(data.upNotice(at: at(6, 50), calendar: calendar) == nil)
    }

    // MARK: Changing

    @Test func theFirstOneCanBeNamedAndMoved() {
        var (data, _, _) = sample()
        var first = data.routine(main)
        first.name = "Wake up"
        first.minutes = 22 * 60
        data.save(first)
        #expect(data.routines(in: main).map(\.name) == ["Evening", "Wake up", "Gym"])
        #expect(data.morning.minutes == 22 * 60)
        #expect(data.mainProfile.name == "Personal")
        first = data.routine(main)
        first.minutes = nil
        data.save(first)
        #expect(!data.morning.reminds)
        #expect(data.routine(main).name == "Wake up")
    }

    @Test func namesDiffer() {
        var (data, _, _) = sample()
        data.save(RoutineProfile(name: "Work"))
        data.save(DayRoutine(name: "evening"))
        data.save(DayRoutine(name: "Morning"))
        data.save(DayRoutine(name: "Work"))
        #expect(data.moreRoutines.map(\.name) == ["Evening", "Gym", "evening 2", "Morning 2", "Work 2"])
        data.save(RoutineProfile(name: "Gym"))
        #expect(data.profiles.last?.name == "Gym 2")
        #expect(Set(data.headings.map { $0.name.lowercased() }).count == data.headings.count)
    }

    @Test func removingOneTakesItsTasks() {
        var (data, gym, evening) = sample()
        done(&data, evening, at: at(21))
        data.removeRoutine(evening)
        #expect(data.tasks.map(\.name) == ["Stretch", "Shower", "Weights"])
        #expect(data.routineResults.isEmpty)
        #expect(data.routines(in: main).map(\.id) == [main, gym])
        data.removeRoutine(evening)
        #expect(data.tasks.count == 3, "gone already")
    }

    @Test func removingTheFirstOneMovesTheNextUp() {
        var (data, _, evening) = sample()
        done(&data, evening, at: at(21))
        data.removeRoutine(main)
        #expect(data.routines(in: main).map(\.name) == ["Evening", "Gym"])
        #expect(data.tasks(in: main).map(\.name) == ["Read", "Tea"])
        #expect(data.morning.minutes == 21 * 60 && data.morning.reminds)
        #expect(data.routineResult(of: main, on: at(22), calendar: calendar) != nil)
        data.removeRoutine(main)
        #expect(data.routines(in: main).map(\.name) == ["Gym"])
        #expect(!data.morning.reminds, "the gym has no start time")
        data.removeRoutine(main)
        #expect(data.tasks.map(\.name) == ["Weights"], "the last one stays")
    }

    @Test func profilesHaveTheirOwn() {
        var (data, _, _) = sample()
        let work = RoutineProfile(name: "Work", weekdays: [4], minutes: 6 * 60)
        data.save(work)
        data.copyTasks(from: main, to: work.id)
        data.copyMoreRoutines(from: main, to: work.id)
        #expect(data.routines(in: work.id).map(\.name) == ["Morning", "Evening", "Gym"])
        #expect(data.routines(on: at(9), calendar: calendar).allSatisfy { $0.profile == work.id })
        #expect(data.tasks(on: at(9), calendar: calendar).count == 5)
        #expect(data.fullName(of: data.routines(in: work.id)[1]) == "Work: Evening")
        #expect(data.tasks.count == 10)
        // On the days of Work only its routines come, on the others only those of the main profile.
        let plan = starts(data, at(5))
        #expect(plan.count == 14)
        #expect(plan.contains { $0.trigger == .weekly(weekday: 4, hour: 6, minute: 0) })
        #expect(!plan.contains { $0.trigger == .weekly(weekday: 4, hour: 7, minute: 0) })
        data.removeProfile(work.id)
        #expect(data.tasks.count == 5)
        #expect(data.moreRoutines.count == 2)
    }

    @Test func xpDoesNotGrowWithMoreRoutines() {
        #expect(Journey.Source.allCases.map(\.limit).reduce(0, +) == 100)
        // A day without tasks in any routine doesn't break the row, and one with tasks in the evening does.
        var data = AppData(tasks: [])
        let evening = DayRoutine(name: "Evening")
        data.save(evening)
        #expect(data.tasks(on: at(9), calendar: calendar).isEmpty)
        data.tasks.append(task("Read", in: evening.id))
        #expect(data.tasks(on: at(9), calendar: calendar).count == 1)
    }
}

@Suite struct VaultDayRoutineTests {
    private func synced(gym: Int? = nil) -> (bench: Bench, gym: UUID, evening: UUID) {
        let (data, gym, evening) = sample(gym: gym)
        var bench = Bench(data)
        bench.sync()
        return (bench, gym, evening)
    }
    private func plain(_ bench: Bench) -> String { (bench.routine ?? "").replacing(#/ \^dl-[0-9a-f]{6}/#, with: "") }
    private func names(_ bench: Bench, _ routine: UUID) -> [String] { bench.data.tasks(in: routine).map(\.name) }

    @Test func eachRoutineGetsAHeading() {
        var (bench, _, _) = synced()
        #expect(plain(bench).hasSuffix("%%\n\n- Stretch (5 min)\n- Shower (5 min)\n\n## Evening\n\n- Read (5 min)\n- Tea (5 min)\n\n## Gym\n\n- Weights (5 min)\n"), "\(plain(bench))")
        let (data, routine) = (bench.data, bench.routine)
        bench.sync()
        #expect(bench.data == data)
        #expect(bench.routine == routine)
    }

    @Test func aTaskCanBeWrittenAndMovedThere() {
        var (bench, gym, evening) = synced()
        bench.routine = bench.routine?.replacingOccurrences(of: "## Evening\n\n", with: "## Evening\n\n- Dishes (4 min)\n")
        bench.sync()
        #expect(names(bench, evening) == ["Dishes", "Read", "Tea"])
        let index = bench.data.tasks.firstIndex { $0.name == "Shower" }!
        bench.data.tasks[index].profileID = gym
        bench.sync()
        #expect(names(bench, main) == ["Stretch"])
        #expect(Set(names(bench, gym)) == ["Shower", "Weights"])
        #expect(plain(bench).contains("- Stretch (5 min)\n\n## Evening"))
    }

    @Test func aProfileAndItsRoutinesCanBeRenamedOnBothSides() {
        var (bench, _, _) = synced()
        let work = RoutineProfile(name: "Work")
        bench.data.save(work)
        bench.data.copyTasks(from: main, to: work.id)
        bench.data.copyMoreRoutines(from: main, to: work.id)
        bench.sync()
        #expect(plain(bench).contains("## Work: Evening\n\n- Read (5 min)"), "\(plain(bench))")
        let evening = bench.data.routines(in: work.id).first { $0.name == "Evening" }!.id, count = bench.data.tasks.count
        // The profile in Dawnline: every heading goes along.
        var office = bench.data.profile(work.id)
        office.name = "Office"
        bench.data.save(office)
        bench.sync()
        #expect(plain(bench).contains("## Office: Evening") && !plain(bench).contains("Work"))
        // Only the profile's heading in Obsidian.
        bench.routine = bench.routine?.replacingOccurrences(of: "## Office\n", with: "## Night shift\n")
        bench.sync()
        bench.sync()
        #expect(bench.data.profile(work.id).name == "Night shift")
        #expect(plain(bench).contains("## Night shift: Evening") && !plain(bench).contains("Office"), "\(plain(bench))")
        // A routine's heading, without the name of its profile.
        bench.routine = bench.routine?.replacingOccurrences(of: "## Night shift: Evening", with: "## After work")
        bench.sync()
        bench.sync()
        #expect(bench.data.routine(evening).name == "After work")
        #expect(plain(bench).contains("## Night shift: After work"))
        #expect(names(bench, evening) == ["Read", "Tea"])
        #expect(bench.data.tasks.count == count)
    }

    @Test func removingOneTakesItsPartOfTheNote() {
        var (bench, _, evening) = synced()
        bench.data.removeRoutine(evening)
        bench.sync()
        #expect(!plain(bench).contains("Evening") && !plain(bench).contains("Read"), "\(plain(bench))")
        bench.data.removeRoutine(main)
        bench.sync()
        #expect(plain(bench).hasSuffix("%%\n\n- Weights (5 min)\n"), "\(plain(bench))")
        #expect(names(bench, main) == ["Weights"])
    }

    /// Random edits on both sides: afterwards both agree, nothing appears twice, nothing is lost, and a second sync changes nothing.
    @Test(arguments: 0..<300) func bothSidesAlwaysAgree(seed: Int) {
        var state = UInt64(seed + 7) &* 0x9E3779B97F4A7C15 | 1
        func roll(_ limit: Int) -> Int {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Int(state % UInt64(limit))
        }
        var (bench, _, _) = synced(gym: roll(2) == 0 ? nil : 17 * 60)
        let work = RoutineProfile(name: "Work")
        bench.data.save(work)
        bench.data.copyTasks(from: main, to: work.id)
        bench.data.copyMoreRoutines(from: main, to: work.id)
        bench.sync()
        var next = 0
        for _ in 0..<12 {
            let before = bench.data.tasks.count
            switch roll(8) {
            case 0:
                let ids = bench.data.allRoutines.map(\.id), index = roll(max(1, before)), id = ids[roll(ids.count)]
                if index < before { bench.data.tasks[index].profileID = id == main ? nil : id }
            case 1:
                next += 1
                var routine = bench.data.allRoutines[roll(bench.data.allRoutines.count)]
                routine.name = "Name \(next)"
                bench.data.save(routine)
            case 2:
                next += 1
                let id = bench.data.allRoutines[roll(bench.data.allRoutines.count)].id
                bench.data.tasks.append(task("New \(next)", in: id == main ? nil : id))
            case 3:
                next += 1
                let headings = bench.data.headings
                if !headings.isEmpty { bench.routine = bench.routine?.replacingOccurrences(of: "## \(headings[roll(headings.count)].name)\n", with: "## Title \(next)\n") }
            case 4:
                next += 1
                var lines = bench.routine!.components(separatedBy: "\n")
                lines.insert("- Written \(next) (3 min)", at: lines.count - roll(3) - 1)
                bench.routine = lines.joined(separator: "\n")
            case 5:
                var lines = bench.routine!.components(separatedBy: "\n")
                let tasks = lines.indices.filter { lines[$0].hasPrefix("- ") }
                if tasks.count > 1 {
                    let line = lines.remove(at: tasks[roll(tasks.count)])
                    let rest = lines.indices.filter { lines[$0].hasPrefix("- ") }
                    lines.insert(line, at: rest[roll(rest.count)])
                }
                bench.routine = lines.joined(separator: "\n")
            case 6:
                next += 1
                bench.data.save(DayRoutine(name: "More \(next)", profile: roll(2) == 0 ? main : work.id, minutes: roll(2) == 0 ? nil : roll(1440)))
            default:
                var profile = bench.data.profile(work.id)
                next += 1
                profile.name = "Job \(next)"
                bench.data.save(profile)
            }
            if roll(3) == 0 { continue }
            let known = Set(bench.data.tasks.map(\.id))
            bench.sync()
            #expect(known.isSubset(of: bench.data.tasks.map(\.id)), "nothing is lost")
            let (data, routine) = (bench.data, bench.routine)
            bench.sync()
            #expect(bench.data == data, "a second sync changes nothing")
            #expect(bench.routine == routine)
            let lines = bench.data.tasks.compactMap(\.vaultID)
            #expect(Set(lines).count == bench.data.tasks.count)
            #expect(bench.routine!.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }.count == bench.data.tasks.count)
            #expect(bench.data.tasks.allSatisfy { task in task.profileID.map { id in bench.data.headings.contains { $0.id == id } } ?? true })
        }
    }
}

@Suite struct LightGlideTests {
    private let start = at(9)

    @Test func itArrivesAndCalmsDown() {
        let glide = LightGlide(from: 0, to: 2, start: start)
        #expect(glide.pose(at: start).place == 0 && glide.pose(at: start).wave == 0)
        #expect(glide.pose(at: start + LightGlide.time) == .resting(at: 2))
        #expect(glide.isOver(at: start + LightGlide.time) && !glide.isOver(at: start + 0.5))
        #expect(glide.pose(at: start - 60).place == 0, "a clock that was set back")
        #expect(abs(glide.pose(at: start + LightGlide.way).place - 2) < 0.0001)
        #expect(glide.pose(at: start + LightGlide.way).wave > 0.9, "the wave goes on for a moment")
    }

    @Test(arguments: [(0.0, 1.0), (0, 5), (3, 1), (1.4, 2)]) func nothingJumps(from: Double, to: Double) {
        let glide = LightGlide(from: from, to: to, start: start)
        var last = glide.pose(at: start)
        for step in 1...150 {
            let pose = glide.pose(at: start + Double(step) / 120)
            #expect(abs(pose.place - last.place) < abs(to - from) * 0.04)
            #expect(abs(pose.wave - last.wave) < 0.06)
            #expect(pose.place > min(from, to) - abs(to - from) * 0.05 && pose.place < max(from, to) + abs(to - from) * 0.05, "only a little over its goal")
            last = pose
        }
        #expect(last == .resting(at: to))
    }

    @Test func itCanWait() {
        let glide = LightGlide(from: 1, to: 0, start: .distantFuture)
        #expect(glide.pose(at: start).place == 1 && glide.pose(at: start).wave == 0)
        #expect(!glide.isOver(at: start))
    }

    /// Both would look nearly the same on the line of the day.
    @Test func morningAndEveningHaveDifferentIcons() {
        #expect(IconCatalog.match("Morning") == "sun.max.fill")
        #expect(IconCatalog.match("Evening") == "moon.stars.fill")
        #expect(IconCatalog.match("Evening routine") == "moon.stars.fill")
        #expect(IconCatalog.match("Gym") == "dumbbell.fill")
    }

    @Test func theWaveIsOnlyBehindIt() {
        let pose = LightGlide(from: 0, to: 1, start: start).pose(at: start + 0.4)
        #expect(pose.ripple(behind: 0) == 0 && pose.ripple(behind: -30) == 0)
        #expect((1...200).contains { abs(pose.ripple(behind: Double($0))) > 0.2 })
        #expect((1...400).allSatisfy { abs(pose.ripple(behind: Double($0))) <= 1 })
        #expect(abs(pose.ripple(behind: 500)) < 0.01, "far away the line is calm")
        #expect(LightGlide.Pose.resting(at: 1).ripple(behind: 20) == 0)
    }
}

@Suite struct RoutinePackTests {
    @Test func severalRoutinesOfOneDayGoIntoOnePack() throws {
        let (data, gym, evening) = sample()
        let pack = try #require(data.pack(OwnPack(name: "My day", profiles: [main, evening, gym], includesTimes: true)))
        #expect(pack.routines.map(\.name) == ["Morning", "Evening", "Gym"])
        #expect(pack.routines.map(\.start) == [420, 1260, nil])
        var other = AppData(tasks: [task("Mine")])
        other.add(pack, routines: [1, 2], to: .newRoutines(in: main, withTimes: true))
        #expect(other.routines(in: main).map(\.name) == ["Morning", "Evening", "Gym"])
        #expect(other.tasks(in: other.moreRoutines[0].id).map(\.name) == ["Read", "Tea"])
        #expect(other.moreRoutines.map(\.minutes) == [1260, nil])
        #expect(other.tasks(in: main).map(\.name) == ["Mine"])
        other.add(pack, routines: [1], to: .newRoutines(in: main, withTimes: false))
        #expect(other.moreRoutines.last?.name == "Evening 2" && other.moreRoutines.last?.minutes == nil)
        other.add(pack, routines: [0], to: .tasks(of: other.moreRoutines[1].id, replacing: true))
        #expect(other.tasks(in: other.moreRoutines[1].id).map(\.name) == ["Stretch", "Shower"])
    }

    @Test func oneRoutineIsSharedAsBefore() throws {
        var data = AppData(tasks: [task("Stretch")])
        data.morning = MorningSettings(minutes: 400, reminds: true)
        let pack = try #require(data.pack(OwnPack(name: "Mine", profiles: [main], includesTimes: true)))
        #expect(pack.routines.map(\.name) == ["Mine"])
        #expect(pack.routines[0].start == nil, "the general start time stays here")
    }
}
