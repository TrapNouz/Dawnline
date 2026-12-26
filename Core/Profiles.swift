import Foundation

/// A kind of day, such as one for work and one for everything else. It has one routine or several, see `DayRoutine`.
public struct RoutineProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    /// Weekdays on which it is used by itself. No two profiles share one.
    public var weekdays: Set<Int>
    /// Its own start time, in minutes after midnight. Nil uses the general one.
    public var minutes: Int?
    /// What its first routine is called, once someone chose a name.
    public var routineName: String?
    public var routineSymbol: String?

    /// The one everyone starts with. Its tasks carry no profile, so older files fit without changes.
    public static let mainID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))

    public init(id: UUID = UUID(), name: String, symbol: String = "person.fill", weekdays: Set<Int> = [], minutes: Int? = nil) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.weekdays = weekdays
        self.minutes = minutes
    }
}

/// A profile chosen for one date.
public struct PlannedDay: Identifiable, Equatable, Sendable {
    public let day: Date
    public let profile: RoutineProfile
    public var id: Date { day }
}

extension AppData {
    public var allProfiles: [RoutineProfile] { [mainProfile] + profiles }
    /// Until a second one is made, nothing about profiles shows.
    public var usesProfiles: Bool { !profiles.isEmpty }

    /// The main one when that profile no longer exists.
    public func profile(_ id: UUID?) -> RoutineProfile { profiles.first { $0.id == id } ?? mainProfile }

    /// Which profile a day has: the one chosen for that date, else the one for its weekday, else the one in use.
    public func profile(on day: Date, calendar: Calendar) -> RoutineProfile {
        if let id = profileDays[Self.dayKey(day, calendar: calendar)] { return profile(id) }
        return usualProfile(weekday: calendar.component(.weekday, from: day))
    }

    func usualProfile(weekday: Int) -> RoutineProfile { allProfiles.first { $0.weekdays.contains(weekday) } ?? profile(currentProfile) }

    /// All tasks of a routine, whatever their weekdays. The first routine of a profile has the profile's ID.
    public func tasks(in routine: UUID) -> [RoutineTask] { tasks.filter { ($0.profileID ?? RoutineProfile.mainID) == routine } }

    /// Someone picks a profile to use now. Where weekdays or a date decide, it counts for today only.
    public mutating func use(_ id: UUID, now: Date, calendar: Calendar) {
        let key = Self.dayKey(now, calendar: calendar), weekday = calendar.component(.weekday, from: now)
        profileDays[key] = nil
        if allProfiles.contains(where: { $0.weekdays.contains(weekday) }) {
            if usualProfile(weekday: weekday).id != id { profileDays[key] = id }
        } else {
            currentProfile = id == RoutineProfile.mainID ? nil : id
        }
    }

    /// Nil lets the weekday decide again.
    public mutating func plan(_ id: UUID?, on day: Date, calendar: Calendar) { profileDays[Self.dayKey(day, calendar: calendar)] = id }

    /// The dates that have a profile of their own, soonest first.
    public func plannedDays(calendar: Calendar) -> [PlannedDay] {
        profileDays.sorted { $0.key < $1.key }.compactMap { key, id in
            Days(calendar: calendar).date(key, nil).map { PlannedDay(day: $0, profile: profile(id)) }
        }
    }

    /// Adds a profile or changes one. Its weekdays are taken from any other that had them.
    /// Names differ, so a heading in a note always means one profile.
    public mutating func save(_ new: RoutineProfile) {
        var profile = new, number = 2
        while allProfiles.contains(where: { $0.id != new.id && $0.name.isSameName(as: profile.name) })
            || new.id != RoutineProfile.mainID && moreRoutines.contains(where: { $0.profile == RoutineProfile.mainID && $0.name.isSameName(as: profile.name) }) {
            profile.name = "\(new.name) \(number)"
            number += 1
        }
        mainProfile.weekdays.subtract(profile.weekdays)
        for i in profiles.indices { profiles[i].weekdays.subtract(profile.weekdays) }
        if profile.id == RoutineProfile.mainID {
            mainProfile = profile
        } else if let i = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[i] = profile
        } else {
            profiles.append(profile)
        }
    }

    /// Copies are tasks of their own: changing one leaves the other alone.
    public mutating func copyTasks(from old: UUID, to new: UUID) {
        tasks += tasks(in: old).map { task in
            var copy = RoutineTask(name: task.name, symbol: task.symbol, minutes: task.minutes, kind: task.kind, weekdays: task.weekdays)
            copy.length = task.length
            copy.profileID = new == RoutineProfile.mainID ? nil : new
            copy.cooldown = task.cooldown
            copy.isHandsFree = task.isHandsFree
            return copy
        }
    }

    /// Removes a profile with its tasks. The main one stays.
    public mutating func removeProfile(_ id: UUID) {
        guard id != RoutineProfile.mainID else { return }
        let gone = Set([id] + moreRoutines.filter { $0.profile == id }.map(\.id))
        tasks.removeAll { $0.profileID.map(gone.contains) ?? false }
        moreRoutines.removeAll { gone.contains($0.id) }
        profiles.removeAll { $0.id == id }
        profileDays = profileDays.filter { $0.value != id }
        if currentProfile == id { currentProfile = nil }
    }

    /// Reorders these tasks of one routine. All others stay where they are, such as those for another weekday.
    public mutating func setOrder(_ ids: [UUID], in routine: UUID) {
        let named = Set(ids)
        let byID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var next = ids.compactMap { byID[$0] }[...]
        for i in tasks.indices where (tasks[i].profileID ?? RoutineProfile.mainID) == routine && named.contains(tasks[i].id) {
            if let task = next.popFirst() { tasks[i] = task }
        }
    }

    /// Dates that have passed need no profile any more.
    mutating func forgetPastDays(now: Date, calendar: Calendar) -> Bool {
        let today = Self.dayKey(now, calendar: calendar), kept = profileDays.filter { $0.key >= today }
        guard kept.count != profileDays.count else { return false }
        profileDays = kept
        return true
    }
}
