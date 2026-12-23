import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()

/// December 2026. The 23rd is a Wednesday.
private func at(_ date: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: date, hour: hour, minute: minute))!
}

/// Personal has Stretch and Shower, Work has Shower and Pack bag.
private func sample(weekdays: Set<Int> = [], minutes: Int? = nil) -> (data: AppData, work: UUID) {
    var data = AppData(tasks: [RoutineTask(name: "Stretch", symbol: "s", minutes: 5), RoutineTask(name: "Shower", symbol: "s", minutes: 10)])
    let work = RoutineProfile(name: "Work", symbol: "briefcase.fill", weekdays: weekdays, minutes: minutes)
    data.save(work)
    for (name, minutes) in [("Shower", 6), ("Pack bag", 3)] {
        var task = RoutineTask(name: name, symbol: "s", minutes: minutes)
        task.profileID = work.id
        data.tasks.append(task)
    }
    return (data, work.id)
}

@Suite struct ProfileTests {
    private func names(_ data: AppData, _ date: Int) -> [String] { data.tasks(on: at(date), calendar: calendar).map(\.name) }

    @Test func eachProfileHasItsOwnTasks() {
        var (data, work) = sample()
        #expect(names(data, 23) == ["Stretch", "Shower"])
        data.use(work, now: at(23), calendar: calendar)
        #expect(names(data, 23) == ["Shower", "Pack bag"])
        #expect(names(data, 28) == ["Shower", "Pack bag"], "it stays until another is chosen")
        data.use(RoutineProfile.mainID, now: at(24), calendar: calendar)
        #expect(names(data, 24) == ["Stretch", "Shower"])
    }

    @Test func aDateBeatsAWeekdayAndThatBeatsTheOneInUse() {
        var (data, work) = sample(weekdays: [2, 3, 4, 5, 6])
        #expect(names(data, 23) == ["Shower", "Pack bag"])
        #expect(names(data, 26) == ["Stretch", "Shower"], "a Saturday")
        data.plan(RoutineProfile.mainID, on: at(24), calendar: calendar)
        data.plan(work, on: at(26), calendar: calendar)
        #expect(names(data, 24) == ["Stretch", "Shower"])
        #expect(names(data, 25) == ["Shower", "Pack bag"])
        #expect(names(data, 26) == ["Shower", "Pack bag"])
        #expect(data.plannedDays(calendar: calendar).map(\.day) == [at(24), at(26)])
        data.plan(nil, on: at(24), calendar: calendar)
        #expect(names(data, 24) == ["Shower", "Pack bag"])
    }

    @Test func pickingOneOnADecidedDayIsForThatDayOnly() {
        var (data, work) = sample(weekdays: [4])
        data.use(RoutineProfile.mainID, now: at(23, 7), calendar: calendar)
        #expect(names(data, 23) == ["Stretch", "Shower"])
        #expect(names(data, 30) == ["Shower", "Pack bag"], "next Wednesday is Work again")
        data.use(work, now: at(23, 8), calendar: calendar)
        #expect(data.profileDays.isEmpty, "back to what the weekday says")
    }

    @Test func passedDatesAreForgotten() {
        var (data, work) = sample()
        data.plan(work, on: at(23), calendar: calendar)
        data.plan(work, on: at(24), calendar: calendar)
        let early = data.refresh(now: at(23, 23, 59), calendar: calendar), late = data.refresh(now: at(24, 0, 1), calendar: calendar)
        #expect(!early)
        #expect(late)
        #expect(data.plannedDays(calendar: calendar).map(\.day) == [at(24)])
    }

    @Test func weekdaysBelongToOneProfileAndNamesDiffer() {
        var (data, _) = sample(weekdays: [2, 3])
        data.save(RoutineProfile(name: "work", weekdays: [3, 4]))
        #expect(data.profiles.map(\.weekdays) == [[2], [3, 4]])
        #expect(data.profiles.map(\.name) == ["Work", "work 2"])
        var main = data.mainProfile
        main.name = "Home"
        main.weekdays = [2, 7]
        data.save(main)
        #expect(data.mainProfile.name == "Home")
        #expect(data.profiles[0].weekdays.isEmpty)
        #expect(data.profiles.count == 2)
    }

    @Test func removingOneTakesItsTasksAndDates() {
        var (data, work) = sample()
        data.use(work, now: at(23), calendar: calendar)
        data.plan(work, on: at(27), calendar: calendar)
        data.removeProfile(work)
        #expect(data.tasks.map(\.name) == ["Stretch", "Shower"])
        #expect(!data.usesProfiles)
        #expect(data.currentProfile == nil)
        #expect(data.profileDays.isEmpty)
        data.removeProfile(RoutineProfile.mainID)
        #expect(data.tasks.count == 2)
    }

    @Test func copyingAndReorderingLeaveTheOtherAlone() {
        var (data, work) = sample()
        data.copyTasks(from: RoutineProfile.mainID, to: work)
        #expect(data.tasks(in: work).map(\.name) == ["Shower", "Pack bag", "Stretch", "Shower"])
        #expect(Set(data.tasks.map(\.id)).count == 6)
        data.setOrder(data.tasks(in: work).reversed().map(\.id), in: work)
        #expect(data.tasks(in: work).map(\.name) == ["Shower", "Stretch", "Pack bag", "Shower"])
        #expect(data.tasks(in: RoutineProfile.mainID).map(\.name) == ["Stretch", "Shower"])
    }

    @Test func presetsGoIntoTheProfileTheyAreAddedTo() {
        var (data, work) = sample()
        data.add(RoutinePreset.all[0], replacing: true, to: work)
        #expect(data.tasks(in: work).count == RoutinePreset.all[0].steps.count)
        #expect(data.tasks(in: RoutineProfile.mainID).count == 2)
    }

    @Test func startTimesFollowTheProfile() {
        var (data, work) = sample(weekdays: [2, 3, 4, 5, 6], minutes: 6 * 60)
        data.morning = MorningSettings(minutes: 9 * 60, reminds: true, startsOnOpen: true)
        #expect(data.morningStart(on: at(23), calendar: calendar) == at(23, 6))
        #expect(data.morningStart(on: at(26), calendar: calendar) == at(26, 9))
        #expect(data.startsOnOpening(at: at(23, 5, 30), calendar: calendar))
        #expect(!data.startsOnOpening(at: at(26, 5, 30), calendar: calendar))
        let plan = NotificationPlan.make(for: data, now: at(23, 5), calendar: calendar)
        #expect(plan.count == 7)
        #expect(plan.contains { $0.trigger == .weekly(weekday: 4, hour: 6, minute: 0) && $0.body.hasPrefix("Shower is first. 10 min") })
        #expect(plan.contains { $0.trigger == .weekly(weekday: 7, hour: 9, minute: 0) && $0.body.hasPrefix("Stretch is first. 16 min") })

        // A day off on Thursday the 31st: that weekday is planned by date, and goes on after it.
        data.plan(RoutineProfile.mainID, on: at(31), calendar: calendar)
        let holiday = NotificationPlan.make(for: data, now: at(23, 5), calendar: calendar)
        #expect(!holiday.contains { if case .weekly(5, _, _) = $0.trigger { true } else { false } })
        let january = calendar.date(byAdding: .day, value: 7, to: at(31, 6))!
        #expect(holiday.filter { $0.id.hasPrefix("morning.5.") }.map(\.trigger) == [.at(at(24, 6)), .at(at(31, 9)), .at(january)])
        #expect(work != RoutineProfile.mainID)
    }

    @Test func theCalendarNamesTheProfile() {
        var (data, _) = sample(weekdays: [4])
        data.morning = MorningSettings(minutes: 7 * 60, reminds: true)
        data.events.addsRoutine = true
        let events = data.eventsForCalendar(now: at(23), calendar: calendar, within: DateInterval(start: at(1), end: at(31)))
        #expect(events.prefix(2).map(\.title) == ["Work routine", "Personal routine"])
    }

    @Test func everythingIsSaved() throws {
        var (data, work) = sample(weekdays: [2], minutes: 400)
        data.plan(work, on: at(27), calendar: calendar)
        #expect(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data)) == data)
    }
}

@Suite struct VaultProfileTests {
    private func synced() -> (bench: Bench, work: UUID) {
        let (data, work) = sample()
        var bench = Bench(data)
        bench.sync()
        return (bench, work)
    }
    private func plain(_ bench: Bench) -> String { (bench.routine ?? "").replacing(#/ \^dl-[0-9a-f]{6}/#, with: "") }
    private func names(_ bench: Bench, _ profile: UUID) -> [String] { bench.data.tasks(in: profile).map(\.name) }

    @Test func eachProfileGetsAHeading() {
        var (bench, _) = synced()
        #expect(plain(bench).hasSuffix("%%\n\n- Stretch (5 min)\n- Shower (10 min)\n\n## Work\n\n- Shower (6 min)\n- Pack bag (3 min)\n"), "\(plain(bench))")
        let (data, routine) = (bench.data, bench.routine)
        bench.sync()
        #expect(bench.data == data)
        #expect(bench.routine == routine)
    }

    @Test func tasksWrittenUnderAHeadingBelongToThatProfile() {
        var (bench, work) = synced()
        bench.routine = bench.routine?.replacingOccurrences(of: "## Work\n\n", with: "## Work\n\n- Iron a shirt (4 min)\n")
        bench.sync()
        #expect(names(bench, work) == ["Iron a shirt", "Shower", "Pack bag"])
        #expect(names(bench, RoutineProfile.mainID) == ["Stretch", "Shower"])
    }

    @Test func movingATaskWorksBothWays() {
        var (bench, work) = synced()
        let i = bench.data.tasks.firstIndex { $0.name == "Stretch" }!
        bench.data.tasks[i].profileID = work
        bench.sync()
        #expect(plain(bench).hasSuffix("- Shower (10 min)\n\n## Work\n\n- Stretch (5 min)\n- Shower (6 min)\n- Pack bag (3 min)\n"), "\(plain(bench))")
        var lines = bench.routine!.components(separatedBy: "\n")
        let bag = lines.remove(at: lines.firstIndex { $0.contains("Pack bag") }!)
        lines.insert(bag, at: lines.firstIndex { $0.contains("(10 min)") }!)
        bench.routine = lines.joined(separator: "\n")
        bench.sync()
        #expect(names(bench, RoutineProfile.mainID) == ["Pack bag", "Shower"])
        #expect(names(bench, work) == ["Stretch", "Shower"])
    }

    @Test func renamingWorksBothWays() {
        var (bench, work) = synced()
        var profile = bench.data.profile(work)
        profile.name = "Office"
        bench.data.save(profile)
        bench.sync()
        #expect(plain(bench).contains("## Office\n\n- Shower (6 min)"))
        #expect(!plain(bench).contains("## Work"))
        bench.routine = bench.routine?.replacingOccurrences(of: "## Office", with: "## Night shift")
        bench.sync()
        #expect(bench.data.profiles.map(\.name) == ["Night shift"])
        #expect(names(bench, work) == ["Shower", "Pack bag"])
        #expect(plain(bench).contains("## Night shift\n\n- Shower (6 min)"))
    }

    @Test func removingAProfileTakesItsPartOfTheNote() {
        var (bench, work) = synced()
        bench.data.removeProfile(work)
        bench.sync()
        #expect(plain(bench).hasSuffix("- Stretch (5 min)\n- Shower (10 min)\n"), "\(plain(bench))")
        #expect(bench.data.tasks.count == 2)
    }

    @Test func otherHeadingsStayTheWritersOwn() {
        var bench = Bench(routine: "# Routine\n\n## First thing\n\n- Stretch (5 min)\n\n## Later\n\n- Shower (10 min)\n")
        bench.sync()
        #expect(bench.data.profiles.isEmpty)
        #expect(names(bench, RoutineProfile.mainID) == ["Stretch", "Shower"])
        let text = plain(bench)
        bench.sync()
        #expect(plain(bench) == text)
        #expect(text.contains("## First thing\n\n- Stretch (5 min)\n\n## Later\n\n- Shower (10 min)"))
    }

    @Test func aLinkFromBeforeProfilesStillOpens() throws {
        var link = VaultLink(bookmark: Data(), name: "Notes")
        link.lastRoutine = "- Stretch (5 min) ^dl-abc123\n"
        let bytes = try JSONEncoder().encode(link)
        #expect(!String(decoding: bytes, as: UTF8.self).contains("lastProfiles"))
        #expect(try JSONDecoder().decode(VaultLink.self, from: bytes) == link)
    }

    /// Random edits on both sides: afterwards both agree, nothing appears twice and a second sync changes nothing.
    @Test(arguments: 0..<300) func bothSidesAlwaysAgree(seed: Int) {
        var state = UInt64(seed) &* 0x9E3779B97F4A7C15 | 1
        func roll(_ limit: Int) -> Int {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Int(state % UInt64(limit))
        }
        var (bench, work) = synced()
        let gym = RoutineProfile(name: "Gym")
        bench.data.save(gym)
        for step in 0..<12 {
            let places: [UUID?] = [nil, work, gym.id]
            switch roll(5) {
            case 0:
                var task = RoutineTask(name: "App \(step)", symbol: "s", minutes: 2)
                task.profileID = places[roll(3)]
                bench.data.tasks.append(task)
            case 1 where !bench.data.tasks.isEmpty: bench.data.tasks[roll(bench.data.tasks.count)].profileID = places[roll(3)]
            case 2 where !bench.data.tasks.isEmpty: bench.data.tasks.swapAt(0, roll(bench.data.tasks.count))
            case 3: bench.routine? += "- Note \(step) (3 min)\n"
            default:
                var lines = bench.routine!.components(separatedBy: "\n")
                let items = lines.indices.filter { lines[$0].hasPrefix("- ") }
                if !items.isEmpty {
                    let line = lines.remove(at: items[roll(items.count)])
                    if roll(3) > 0 { lines.insert(line, at: 5 + roll(max(1, lines.count - 5))) }
                }
                bench.routine = lines.joined(separator: "\n")
            }
            if roll(2) == 0 { bench.sync() }
        }
        bench.sync()
        let (data, routine) = (bench.data, bench.routine)
        #expect(Set(data.tasks.map(\.name)).count >= data.tasks.count - 1, "only Shower is there twice")
        let note = VaultNote(routine ?? ""), sections = note.sections
        for profile in data.allProfiles {
            let written = note.elements.enumerated().compactMap { index, element -> String? in
                guard case .block(let block) = element, let line = RoutineLine(block.head) else { return nil }
                return (sections[index] ?? "Personal") == profile.name ? line.name : nil
            }
            #expect(written == data.tasks(in: profile.id).map(\.name), "\(profile.name) in:\n\(routine ?? "")")
        }
        bench.sync()
        #expect(bench.data == data)
        #expect(bench.routine == routine)
    }
}
