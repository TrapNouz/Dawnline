import Foundation

/// One of the routines of a day, such as the morning, the gym or the evening.
/// Each profile starts with one. That one has the ID of its profile, so everything from before there were several still fits.
public struct DayRoutine: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    /// The profile whose days it is part of.
    public var profile: UUID
    /// When it starts, in minutes after midnight. Nil for one that is started by hand.
    public var minutes: Int?
    /// When it was last started, in any way.
    public var lastStart: Date?
    /// When the app was last open at or after its start time.
    public var lastAnswer: Date?

    /// The one its profile came with.
    public var isFirst: Bool { id == profile }

    public init(id: UUID = UUID(), name: String, symbol: String = DayRoutine.symbol, profile: UUID = RoutineProfile.mainID, minutes: Int? = nil) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.profile = profile
        self.minutes = minutes
    }

    public static let symbol = "sun.horizon.fill"

    /// "Evening routine", for places that say nothing else about it.
    public var fullName: String { name.lowercased().hasSuffix("routine") ? name : "\(name) routine" }

    /// What the first one is called until someone gives it a name.
    static func usualName(minutes: Int?) -> String {
        switch minutes ?? 7 * 60 {
        case 4 * 60..<12 * 60: "Morning"
        case 12 * 60..<17 * 60: "Afternoon"
        default: "Evening"
        }
    }

    static func usualSymbol(minutes: Int?) -> String {
        switch minutes ?? 7 * 60 {
        case 4 * 60..<12 * 60: "sunrise.fill"
        case 12 * 60..<17 * 60: "sun.max.fill"
        default: "moon.stars.fill"
        }
    }
}

extension AppData {
    // MARK: Which ones there are

    private func firstRoutine(of profile: RoutineProfile) -> DayRoutine {
        let minutes = morning.reminds ? profile.minutes ?? morning.minutes : nil
        var first = DayRoutine(id: profile.id, name: profile.routineName ?? DayRoutine.usualName(minutes: minutes),
                               symbol: profile.routineSymbol ?? DayRoutine.usualSymbol(minutes: minutes), profile: profile.id, minutes: minutes)
        first.lastStart = morning.lastStart
        first.lastAnswer = morning.lastAnswer
        return first
    }

    /// The routines of a profile in the order of the day. One without a start time stays where it was made.
    public func routines(in profile: UUID) -> [DayRoutine] {
        var all = [firstRoutine(of: self.profile(profile))] + moreRoutines.filter { $0.profile == profile }
        let places = all.indices.filter { all[$0].minutes != nil }
        let timed = places.map { (place: $0, routine: all[$0]) }.sorted { ($0.routine.minutes ?? 0, $0.place) < ($1.routine.minutes ?? 0, $1.place) }
        for (place, next) in zip(places, timed) { all[place] = next.routine }
        return all
    }

    /// Every routine there is, profile by profile.
    public var allRoutines: [DayRoutine] { allProfiles.flatMap { routines(in: $0.id) } }

    /// Those of a day, with the ones that have no tasks then.
    public func routines(on day: Date, calendar: Calendar) -> [DayRoutine] { routines(in: profile(on: day, calendar: calendar).id) }

    /// The first one of the main profile when that routine no longer exists.
    public func routine(_ id: UUID?) -> DayRoutine { moreRoutines.first { $0.id == id } ?? firstRoutine(of: profile(id)) }

    /// Until a second one is made, nothing about several shows.
    public func hasSeveralRoutines(in profile: UUID) -> Bool { moreRoutines.contains { $0.profile == profile } }

    /// What it goes by where all profiles are in one list.
    public func fullName(of routine: DayRoutine) -> String {
        let profile = profile(routine.profile).name
        guard hasSeveralRoutines(in: routine.profile) else { return profile }
        return usesProfiles ? "\(profile): \(routine.name)" : routine.name
    }

    /// A routine's tasks on one day.
    public func tasks(in routine: UUID, on day: Date, calendar: Calendar) -> [RoutineTask] {
        let weekday = calendar.component(.weekday, from: day)
        return tasks(in: routine).filter { $0.weekdays.contains(weekday) }
    }

    // MARK: The one for now

    /// How long before its start time a routine takes the place of the one before it.
    static let ahead: TimeInterval = 3600

    /// The routine that fits the time: the latest that is due and not done, so a morning that was missed doesn't stand in the way of the evening.
    /// When everything that is due is done, the last of those stays until the next one's time comes.
    public func routineForNow(at now: Date, calendar: Calendar) -> DayRoutine {
        let all = routines(on: now, calendar: calendar), planned = all.filter { !tasks(in: $0.id, on: now, calendar: calendar).isEmpty }
        let left = planned.filter { routineResult(of: $0.id, on: now, calendar: calendar) == nil }
        func isDue(_ routine: DayRoutine) -> Bool { start(of: routine, on: now, calendar: calendar).map { now >= $0.addingTimeInterval(-Self.ahead) } ?? false }
        if let due = left.last(where: isDue) { return due }
        if let free = left.first(where: { $0.minutes == nil }) { return free }
        return planned.last { !left.contains($0) } ?? left.first ?? all[0]
    }

    /// The next one today that is not done. For the words under a routine that is.
    public func routineAfter(_ id: UUID, at now: Date, calendar: Calendar) -> DayRoutine? {
        let all = routines(on: now, calendar: calendar)
        guard let place = all.firstIndex(where: { $0.id == id }) else { return nil }
        return all[(place + 1)...].first { !tasks(in: $0.id, on: now, calendar: calendar).isEmpty && routineResult(of: $0.id, on: now, calendar: calendar) == nil }
    }

    /// The one that begins the day, for someone who just got up.
    public func routineForGettingUp(on day: Date, calendar: Calendar) -> DayRoutine {
        let all = routines(on: day, calendar: calendar)
        return all.first { !tasks(in: $0.id, on: day, calendar: calendar).isEmpty } ?? all[0]
    }

    // MARK: Start times

    /// When it should start on that day. Nil without a start time, or on a day without tasks.
    public func start(of routine: DayRoutine, on day: Date, calendar: Calendar) -> Date? {
        guard let minutes = routine.minutes, !tasks(in: routine.id, on: day, calendar: calendar).isEmpty else { return nil }
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
    }

    /// It was started today, or the app was opened after its notification. No more are needed today.
    public func isAnswered(_ routine: DayRoutine, at now: Date, calendar: Calendar) -> Bool {
        [routine.lastStart, routine.lastAnswer].contains { $0.map { calendar.isDate($0, inSameDayAs: now) } ?? false }
    }

    private mutating func note(_ id: UUID, _ edit: (inout Date?, inout Date?) -> Void) {
        if let index = moreRoutines.firstIndex(where: { $0.id == id }) {
            var (start, answer) = (moreRoutines[index].lastStart, moreRoutines[index].lastAnswer)
            edit(&start, &answer)
            (moreRoutines[index].lastStart, moreRoutines[index].lastAnswer) = (start, answer)
        } else {
            var (start, answer) = (morning.lastStart, morning.lastAnswer)
            edit(&start, &answer)
            (morning.lastStart, morning.lastAnswer) = (start, answer)
        }
    }

    public mutating func noteStart(of id: UUID, at now: Date) { note(id) { start, _ in start = now } }

    /// The app is open at `now`. Returns true when that answered a notification from today.
    @discardableResult
    public mutating func answerMorning(at now: Date, calendar: Calendar) -> Bool {
        let waiting = routines(on: now, calendar: calendar).filter { routine in
            start(of: routine, on: now, calendar: calendar).map { $0 <= now } ?? false && !isAnswered(routine, at: now, calendar: calendar)
        }
        for routine in waiting { note(routine.id) { _, answer in answer = now } }
        return !waiting.isEmpty
    }

    /// A start time that was just moved to later today counts today, even after an earlier one was answered.
    public mutating func renewMorning(since old: AppData, at now: Date, calendar: Calendar) {
        guard run?.isOver ?? true else { return }
        let before = Dictionary(old.routines(on: now, calendar: calendar).map { ($0.id, old.start(of: $0, on: now, calendar: calendar)) }, uniquingKeysWith: { first, _ in first })
        for routine in routines(on: now, calendar: calendar) {
            guard let start = start(of: routine, on: now, calendar: calendar), start > now, start != before[routine.id] ?? nil else { continue }
            note(routine.id) { ($0, $1) = (nil, nil) }
        }
    }

    /// Opening the app now should start the routine for now: around its start time, once a day.
    public func startsOnOpening(at now: Date, calendar: Calendar) -> Bool {
        let routine = routineForNow(at: now, calendar: calendar)
        guard morning.reminds, morning.startsOnOpen, run == nil, let start = start(of: routine, on: now, calendar: calendar) else { return false }
        if let last = routine.lastStart, calendar.isDate(last, inSameDayAs: now) { return false }
        return now >= start.addingTimeInterval(-Self.early) && now <= start.addingTimeInterval(Self.late)
    }

    /// When the routine that is going was started, or the last one.
    public var lastStart: Date? {
        if let run { return routine(run.routine).lastStart }
        return ([morning.lastStart] + moreRoutines.map(\.lastStart)).compactMap { $0 }.max()
    }

    // MARK: Making and changing

    /// Adds a routine or changes one. Names differ within a profile, and so do the headings in a note.
    public mutating func save(_ new: DayRoutine) {
        var routine = new, number = 2
        func isTaken(_ name: String) -> Bool {
            routines(in: new.profile).contains { $0.id != new.id && $0.name.isSameName(as: name) }
                || !new.isFirst && new.profile == RoutineProfile.mainID && profiles.contains { $0.name.isSameName(as: name) }
        }
        while isTaken(routine.name) {
            routine.name = "\(new.name) \(number)"
            number += 1
        }
        guard routine.isFirst else {
            if let index = moreRoutines.firstIndex(where: { $0.id == routine.id }) { moreRoutines[index] = routine } else { moreRoutines.append(routine) }
            return
        }
        var profile = profile(routine.id)
        let old = firstRoutine(of: profile)
        if routine.name != old.name { profile.routineName = routine.name }
        if routine.symbol != old.symbol { profile.routineSymbol = routine.symbol }
        if routine.minutes != old.minutes {
            morning.reminds = routine.minutes != nil
            if let minutes = routine.minutes { setStart(minutes, of: &profile) }
        }
        put(profile)
    }

    /// The general time belongs to every profile that has none of its own.
    private mutating func setStart(_ minutes: Int, of profile: inout RoutineProfile) {
        if usesProfiles { profile.minutes = minutes } else { (morning.minutes, profile.minutes) = (minutes, nil) }
    }

    private mutating func put(_ profile: RoutineProfile) {
        if profile.id == mainProfile.id { mainProfile = profile } else if let index = profiles.firstIndex(where: { $0.id == profile.id }) { profiles[index] = profile }
    }

    /// Removes a routine with its tasks. When it is the first one, the next takes its place. The last one of a profile stays.
    public mutating func removeRoutine(_ id: UUID) {
        let old = routine(id)
        guard old.id == id, let next = old.isFirst ? moreRoutines.first(where: { $0.profile == old.profile }) : old else { return }
        if run?.routine == id { run = nil }
        tasks.removeAll { ($0.profileID ?? RoutineProfile.mainID) == id }
        routineResults.removeAll { $0.profile == id }
        moreRoutines.removeAll { $0.id == next.id }
        guard old.isFirst else { return }
        for index in tasks.indices where tasks[index].profileID == next.id { tasks[index].profileID = id == RoutineProfile.mainID ? nil : id }
        for index in routineResults.indices where routineResults[index].profile == next.id { routineResults[index].profile = id }
        var profile = profile(id)
        (profile.routineName, profile.routineSymbol) = (next.name, next.symbol)
        if let minutes = next.minutes {
            setStart(minutes, of: &profile)
            morning.reminds = true
        } else if !usesProfiles {
            morning.reminds = false
        }
        (morning.lastStart, morning.lastAnswer) = (next.lastStart, next.lastAnswer)
        put(profile)
    }

    /// Gives a profile copies of what another one has besides its first routine.
    public mutating func copyMoreRoutines(from old: UUID, to new: UUID) {
        for routine in moreRoutines.filter({ $0.profile == old }) {
            let copy = DayRoutine(name: routine.name, symbol: routine.symbol, profile: new, minutes: routine.minutes)
            save(copy)
            copyTasks(from: routine.id, to: copy.id)
        }
    }

    // MARK: Headings

    /// Every part of the routine note that has a heading: all but the first routine of the main profile, whose tasks stand at the top.
    var headings: [(id: UUID, name: String)] {
        profiles.map { ($0.id, $0.name.oneLine) } + moreRoutines.map { ($0.id, heading(of: $0)) }
    }

    /// "Evening", or "Work: Evening" for one of another profile.
    private func heading(of routine: DayRoutine) -> String {
        routine.profile == RoutineProfile.mainID ? routine.name.oneLine : "\(profile(routine.profile).name.oneLine): \(routine.name.oneLine)"
    }

    /// Takes over a name that was changed in the note.
    mutating func rename(_ id: UUID, toHeading heading: String) {
        if let index = profiles.firstIndex(where: { $0.id == id }) { return profiles[index].name = heading }
        guard let index = moreRoutines.firstIndex(where: { $0.id == id }) else { return }
        let start = "\(profile(moreRoutines[index].profile).name.oneLine): "
        let name = heading.lowercased().hasPrefix(start.lowercased()) ? String(heading.dropFirst(start.count)) : heading
        if !name.isEmpty { moreRoutines[index].name = name }
    }
}

extension RoutineRun {
    /// The routine these tasks are from.
    public var routine: UUID { tasks.first?.profileID ?? RoutineProfile.mainID }
}
