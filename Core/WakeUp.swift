import Foundation

/// Someone got up: an automation of Apple's Shortcuts app said that their alarm is off, that they woke up or that their iPhone left the charger.
/// An app of its own can't notice that. iOS puts it to sleep, and tells it about steps only about once an hour.
extension AppData {
    /// How long before and after the start time it counts. Without a start time, these hours of the day.
    static let upEarly: TimeInterval = 4 * 3600, upLate: TimeInterval = 6 * 3600, upHours = 3..<14
    /// A second alarm counts again. The charger a minute after the alarm does not, and neither does anything later in the day.
    static let upAgain: ClosedRange<TimeInterval> = 600...7200

    /// What to tell someone who just got up. Nil when there is nothing to say: the routine was started already, nothing is planned today, they have seen it, or it isn't their morning.
    public func upNotice(at now: Date, calendar: Calendar) -> PlannedNotification? {
        let tasks = tasks(on: now, calendar: calendar)
        guard let first = tasks.first, run?.isOver ?? true, routineResult(on: now, calendar: calendar) == nil else { return nil }
        if let last = morning.lastStart, calendar.isDate(last, inSameDayAs: now) { return nil }
        let told = morning.wakeUps.filter { calendar.isDate($0, inSameDayAs: now) && $0 <= now }
        if let earliest = told.first, let latest = told.last {
            guard now.timeIntervalSince(latest) >= Self.upAgain.lowerBound, now.timeIntervalSince(earliest) <= Self.upAgain.upperBound else { return nil }
            if let seen = morning.sawWakeUp, seen >= latest { return nil }
        }
        if let start = morningStart(on: now, calendar: calendar) {
            guard now >= start.addingTimeInterval(-Self.upEarly), now <= start.addingTimeInterval(Self.upLate) else { return nil }
        } else {
            guard Self.upHours.contains(calendar.component(.hour, from: now)) else { return nil }
        }
        return Self.upNotice(first: first.name, minutes: minutes(of: tasks), at: now, id: NotificationPlan.upID)
    }

    /// The same thing only to look at. A tap on it does nothing.
    public func upSample(at now: Date, calendar: Calendar) -> PlannedNotification {
        let tasks = tasks(on: now, calendar: calendar)
        return Self.upNotice(first: tasks.first?.name ?? "Drink water", minutes: tasks.isEmpty ? 30 : minutes(of: tasks), at: now, id: NotificationPlan.upSampleID)
    }

    private static func upNotice(first: String, minutes: Int, at now: Date, id: String) -> PlannedNotification {
        .init(id: id, title: "You're up", body: "Your routine is ready. \(first) is first, \(minutes) min in all. Tap to start.", trigger: .at(now))
    }

    /// Remembers that someone was told, so that it is not said again and again.
    public mutating func gotUp(at now: Date, calendar: Calendar) -> PlannedNotification? {
        guard let notice = upNotice(at: now, calendar: calendar) else { return nil }
        morning.wakeUps = morning.wakeUps.filter { calendar.isDate($0, inSameDayAs: now) && $0 <= now } + [now]
        return notice
    }

    /// The app is open, so they have seen it. Returns true when that is new.
    @discardableResult
    public mutating func sawWakeUp(at now: Date, calendar: Calendar) -> Bool {
        guard let last = morning.wakeUps.last, calendar.isDate(last, inSameDayAs: now), last <= now, morning.sawWakeUp.map({ $0 < last }) ?? true else { return false }
        morning.sawWakeUp = now
        return true
    }
}

extension NotificationPlan {
    /// Sent at once. A tap on it starts the routine, like on the one at the start time.
    public static let upID = morningPrefix + "up"
    public static let upSampleID = "sample.up"
}
