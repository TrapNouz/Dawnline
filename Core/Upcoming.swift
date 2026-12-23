import Foundation

/// A part of the to-do screen that can be hidden.
public enum TodoPart: String, Codable, CaseIterable, Sendable {
    case today, folders, lists, upcoming, done
}

/// What the to-do screen shows. Hiding a part never changes what is in it.
public struct TodoView: Codable, Equatable, Sendable {
    public var hidden: Set<TodoPart> = []
    public var opensUpcoming = false

    public init() {}

    public func shows(_ part: TodoPart) -> Bool { !hidden.contains(part) }

    public mutating func show(_ part: TodoPart, _ on: Bool) {
        if on { hidden.remove(part) } else { hidden.insert(part) }
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // A part that only a later version knows is left out, instead of making the whole file unreadable.
        hidden = Set((try values.decodeIfPresent([String].self, forKey: .hidden) ?? []).compactMap(TodoPart.init))
        opensUpcoming = try values.decodeIfPresent(Bool.self, forKey: .opensUpcoming) ?? false
    }
}

/// To-dos for later days under one heading.
public struct UpcomingGroup: Equatable, Identifiable, Sendable {
    public enum When: Hashable, Sendable {
        case tomorrow, day(Date), nextWeek, laterThisMonth
        /// The first day of that month.
        case month(Date)
    }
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
}
