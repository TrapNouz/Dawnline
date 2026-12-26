import Foundation

/// How a day's routine went, kept until the next day.
public struct RoutineResult: Codable, Equatable, Sendable {
    /// "2026-12-23"
    public var day: String
    public var profile: UUID
    public var finished: Int
    public var total: Int
    /// It was a routine for the evening. Its light went out instead of coming up.
    public var wasEvening: Bool?

    public var isComplete: Bool { finished >= total }
}

/// What to greet with.
public enum DayPart: Equatable, Sendable {
    case morning, afternoon, evening

    public init(at date: Date, calendar: Calendar) {
        switch calendar.component(.hour, from: date) {
        case 4..<12: self = .morning
        case 12..<17: self = .afternoon
        default: self = .evening
        }
    }
}

extension AppData {
    /// Today's result, for the profile in use.
    public func routineResult(on date: Date, calendar: Calendar) -> RoutineResult? {
        let day = Self.dayKey(date, calendar: calendar), profile = profile(on: date, calendar: calendar).id
        return routineResults.first { $0.day == day && $0.profile == profile }
    }

    /// A routine that is started in the evening gets darker as it goes on, until it is time to sleep.
    public func isEveningRun(endedAt end: Date, calendar: Calendar) -> Bool {
        let start = morning.lastStart ?? end
        return DayPart(at: start, calendar: calendar) != .morning && Sky.isDark(at: start, calendar: calendar)
    }

    /// The result of doing all of today's tasks.
    public func finishedForToday(at now: Date, calendar: Calendar) -> RoutineResult {
        let count = tasks(on: now, calendar: calendar).count
        return RoutineResult(day: Self.dayKey(now, calendar: calendar), profile: profile(on: now, calendar: calendar).id, finished: count, total: count)
    }

    /// Leaves the run. One that reached its end counts for the day it was started; one that was broken off, or in which nothing got done, does not.
    public mutating func closeRun(at now: Date, calendar: Calendar) {
        defer { run = nil }
        guard let run, let ended = run.endedAt, !run.finished.isEmpty else { return }
        let day = Self.dayKey(morning.lastStart ?? ended, calendar: calendar)
        guard day == Self.dayKey(now, calendar: calendar) else { return }
        let new = RoutineResult(day: day, profile: run.tasks.first?.profileID ?? RoutineProfile.mainID, finished: run.finished.count, total: run.tasks.count,
                                wasEvening: isEveningRun(endedAt: ended, calendar: calendar))
        routineResults.removeAll { $0.day != day }
        if let index = routineResults.firstIndex(where: { $0.profile == new.profile }) {
            // Doing it a second time, for a part of it, takes nothing away.
            if new.isComplete || !routineResults[index].isComplete { routineResults[index] = new }
        } else {
            routineResults.append(new)
        }
    }
}
