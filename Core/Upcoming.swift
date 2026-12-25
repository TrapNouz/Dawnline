import Foundation

/// A part of the to-do screen that can be hidden.
public enum TodoPart: String, Codable, CaseIterable, Sendable {
    case today, folders, lists, upcoming, done
}

/// What the to-do screen shows. Hiding a part never changes what is in it.
public struct TodoView: Codable, Equatable, Sendable {
    public var hidden: Set<TodoPart> = []
    /// The Upcoming on the page. Each folder remembers its own.
    public var opensUpcoming = false
    /// All later to-dos in one place on the page, instead of each in its folder.
    public var gathersUpcoming = false
    /// A small tag on everything says which folder it is in, or that it is in none.
    public var showsTags = true

    public init() {}

    public func shows(_ part: TodoPart) -> Bool { !hidden.contains(part) }
    /// Folders have an Upcoming of their own.
    public var upcomingIsInFolders: Bool { shows(.upcoming) && !gathersUpcoming }

    public mutating func show(_ part: TodoPart, _ on: Bool) {
        if on { hidden.remove(part) } else { hidden.insert(part) }
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // A part that only a later version knows is left out, instead of making the whole file unreadable.
        hidden = Set((try values.decodeIfPresent([String].self, forKey: .hidden) ?? []).compactMap(TodoPart.init))
        opensUpcoming = try values.decodeIfPresent(Bool.self, forKey: .opensUpcoming) ?? false
        gathersUpcoming = try values.decodeIfPresent(Bool.self, forKey: .gathersUpcoming) ?? false
        showsTags = try values.decodeIfPresent(Bool.self, forKey: .showsTags) ?? true
    }
}

/// To-dos for later days under one heading.
public struct UpcomingGroup: Equatable, Identifiable, Sendable {
    public enum When: Hashable, Sendable {
        case tomorrow, day(Date), nextWeek, laterThisMonth
        /// The first day of that month.
        case month(Date)
    }
    /// How to name a later day that stands on its own.
    public enum DayName: Sendable { case tomorrow, weekday, date, dateWithYear }

    public let when: When
    public var items: [TodoItem]
    public var id: When { when }

    /// Single days for the week ahead, then what is left of next week, then months. Keeps the order it is given.
    public static func make(_ items: [TodoItem], now: Date, calendar: Calendar) -> [UpcomingGroup] {
        let today = calendar.startOfDay(for: now)
        let week = calendar.date(byAdding: .day, value: 7, to: today).flatMap { calendar.dateInterval(of: .weekOfYear, for: $0) }
        var groups: [UpcomingGroup] = []
        for item in items {
            guard let due = item.due else { continue }
            let day = calendar.startOfDay(for: due)
            let distance = calendar.dateComponents([.day], from: today, to: day).day ?? 0
            let when: When
            if distance <= 1 { when = .tomorrow }
            else if distance < 7 { when = .day(day) }
            else if let week, day < week.end { when = .nextWeek }
            else if calendar.isDate(day, equalTo: today, toGranularity: .month) { when = .laterThisMonth }
            else { when = .month(calendar.dateInterval(of: .month, for: day)?.start ?? day) }
            if groups.last?.when == when { groups[groups.count - 1].items.append(item) } else { groups.append(UpcomingGroup(when: when, items: [item])) }
        }
        return groups
    }

    /// The weekday says enough for the week ahead, and the date for most of a year.
    public static func name(of day: Date, now: Date, calendar: Calendar) -> DayName {
        let today = calendar.startOfDay(for: now), day = calendar.startOfDay(for: day)
        let distance = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        if distance <= 1 { return .tomorrow }
        if distance < 7 { return .weekday }
        return day < calendar.date(byAdding: .month, value: 10, to: today) ?? day ? .date : .dateWithYear
    }
}
