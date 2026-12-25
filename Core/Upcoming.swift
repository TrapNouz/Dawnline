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
    /// Later to-dos wait in an Upcoming in their folder. Otherwise all of them are in one place on the page.
    public var keepsUpcomingInFolders = false
    /// A small tag on everything says which folder it is in, or that it is in none.
    public var showsTags = true

    public init() {}

    public func shows(_ part: TodoPart) -> Bool { !hidden.contains(part) }
    /// Folders have an Upcoming of their own.
    public var upcomingIsInFolders: Bool { shows(.upcoming) && keepsUpcomingInFolders }

    public mutating func show(_ part: TodoPart, _ on: Bool) {
        if on { hidden.remove(part) } else { hidden.insert(part) }
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // A part that only a later version knows is left out, instead of making the whole file unreadable.
        hidden = Set((try values.decodeIfPresent([String].self, forKey: .hidden) ?? []).compactMap(TodoPart.init))
        opensUpcoming = try values.decodeIfPresent(Bool.self, forKey: .opensUpcoming) ?? false
        // Until 2.3.0 it was the other way round, and saved as "gathersUpcoming" whether someone had chosen it or not.
        keepsUpcomingInFolders = try values.decodeIfPresent(Bool.self, forKey: .keepsUpcomingInFolders) ?? false
        showsTags = try values.decodeIfPresent(Bool.self, forKey: .showsTags) ?? true
    }
}

/// The to-dos of one later day.
public struct UpcomingDay: Equatable, Identifiable, Sendable {
    /// How to name a later day.
    public enum Name: Sendable { case tomorrow, weekday, date, dateWithYear }

    /// Its first moment.
    public let day: Date
    public var items: [TodoItem]
    public var id: Date { day }

    /// Keeps the order it is given, which goes by day.
    public static func make(_ items: [TodoItem], calendar: Calendar) -> [UpcomingDay] {
        var days: [UpcomingDay] = []
        for item in items {
            guard let due = item.due else { continue }
            let day = calendar.startOfDay(for: due)
            if days.last?.day == day { days[days.count - 1].items.append(item) } else { days.append(UpcomingDay(day: day, items: [item])) }
        }
        return days
    }

    /// The weekday says enough for the week ahead, and the date for most of a year.
    public static func name(of day: Date, now: Date, calendar: Calendar) -> Name {
        let today = calendar.startOfDay(for: now), day = calendar.startOfDay(for: day)
        let distance = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        if distance <= 1 { return .tomorrow }
        if distance < 7 { return .weekday }
        return day < calendar.date(byAdding: .month, value: 10, to: today) ?? day ? .date : .dateWithYear
    }
}
