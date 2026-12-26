import Foundation

/// Something from the person's own calendars. Only shown here, never saved or changed.
public struct DayEvent: Identifiable, Equatable, Sendable {
    /// A repeating event has the same identifier every time, so its start is part of it.
    public var id: String { "\(eventID) \(start.timeIntervalSinceReferenceDate)" }
    public let eventID: String
    public let title: String
    public let start: Date
    public let end: Date
    public let isAllDay: Bool
    /// The calendar's colour as 0xRRGGBB.
    public let colour: UInt32

    public init(eventID: String, title: String, start: Date, end: Date, isAllDay: Bool = false, colour: UInt32 = 0x8E8E93) {
        self.eventID = eventID
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.colour = colour
    }
}

/// A to-do or a morning as it should stand in Dawnline's own calendar.
public struct OwnEvent: Equatable, Sendable {
    /// Opens Dawnline, and is how the event is recognised later.
    public let link: String
    public let title: String
    public let notes: String
    public let start: Date
    /// The same as `start` for an all-day event.
    public let end: Date
    public let isAllDay: Bool

    public static let scheme = "dawnline://"

    public init(link: String, title: String, notes: String, start: Date, end: Date, isAllDay: Bool) {
        self.link = link
        self.title = title
        self.notes = notes
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
    }
}

extension AppData {
    /// How long a to-do with a time takes up in the calendar.
    static let todoMinutes = 30
    /// How many mornings are put in ahead.
    static let mornings = 14

    /// Open to-dos with a date, and the coming mornings once a morning time is set.
    /// Apple's own reminders stay out: Calendar can already show those.
    public func eventsForCalendar(now: Date, calendar: Calendar, within days: DateInterval) -> [OwnEvent] {
        var events: [OwnEvent] = !self.events.addsTodos ? [] : todos.compactMap { item in
            guard let due = item.due, !item.isDone, item.reminderID == nil else { return nil }
            let start = item.hasTime ? due : calendar.startOfDay(for: due)
            guard start >= days.start, start < days.end else { return nil }
            return OwnEvent(link: "\(OwnEvent.scheme)todo/\(item.id.uuidString)", title: item.title, notes: item.notes, start: start,
                            end: item.hasTime ? start.addingTimeInterval(Double(Self.todoMinutes) * 60) : start, isAllDay: !item.hasTime)
        }
        guard self.events.addsRoutine else { return events }
        let today = calendar.startOfDay(for: now)
        for offset in 0..<Self.mornings {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let profile = profile(on: day, calendar: calendar), hasSeveral = hasSeveralRoutines(in: profile.id)
            let date = calendar.dateComponents([.year, .month, .day], from: day)
            for routine in routines(in: profile.id) {
                guard let start = start(of: routine, on: day, calendar: calendar) else { continue }
                let tasks = tasks(in: routine.id, on: day, calendar: calendar)
                events.append(OwnEvent(link: "\(OwnEvent.scheme)routine/\(date.year ?? 0)-\(date.month ?? 0)-\(date.day ?? 0)" + (routine.isFirst ? "" : "/\(routine.id.uuidString)"),
                                       title: hasSeveral ? routine.fullName : usesProfiles ? "\(profile.name) routine" : "Morning routine",
                                       notes: tasks.map { "\($0.name), \($0.lengthText)" }.joined(separator: "\n"), start: start,
                                       end: start.addingTimeInterval(duration(of: tasks)), isAllDay: false))
            }
        }
        return events
    }
}

public struct CalendarSettings: Codable, Equatable, Sendable {
    /// Shows today's events under the routine.
    public var isOn = false
    /// What goes into Dawnline's own calendar: to-dos with a date, and mornings once there is a start time.
    public var addsTodos = false
    public var addsRoutine = false
    /// The identifier of that calendar, once made.
    public var ownCalendar: String?
    /// Calendars that should not show up here.
    public var hiddenCalendars: Set<String> = []
    public init() {}

    public var addsTasks: Bool { addsTodos || addsRoutine }
    public mutating func stopAdding() { (addsTodos, addsRoutine) = (false, false) }

    private enum OldKeys: String, CodingKey { case addsTasks }

    /// Written out because both were one switch before.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let both = try decoder.container(keyedBy: OldKeys.self).decodeIfPresent(Bool.self, forKey: .addsTasks) ?? false
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        addsTodos = try values.decodeIfPresent(Bool.self, forKey: .addsTodos) ?? both
        addsRoutine = try values.decodeIfPresent(Bool.self, forKey: .addsRoutine) ?? both
        ownCalendar = try values.decodeIfPresent(String.self, forKey: .ownCalendar)
        hiddenCalendars = try values.decodeIfPresent(Set<String>.self, forKey: .hiddenCalendars) ?? []
    }
}

extension [DayEvent] {
    /// What is still to come or going on today. All-day events come first.
    public func left(at now: Date, calendar: Calendar) -> [DayEvent] {
        guard let today = calendar.dateInterval(of: .day, for: now) else { return [] }
        return filter { event in
            guard event.start < today.end, event.end > today.start else { return false }
            return event.isAllDay || event.end > now || event.start >= now
        }
        .sorted { a, b in
            if a.isAllDay != b.isAllDay { return a.isAllDay }
            return (a.start, a.title) < (b.start, b.title)
        }
    }

    /// The first event that would begin before a routine started now is over.
    public func firstClash(startingAt now: Date, minutes: Int) -> DayEvent? {
        let end = now.addingTimeInterval(Double(minutes) * 60)
        return filter { !$0.isAllDay && $0.start > now && $0.start < end }.min { $0.start < $1.start }
    }
}
