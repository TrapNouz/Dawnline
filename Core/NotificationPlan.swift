import Foundation

public struct PlannedNotification: Equatable, Sendable {
    public enum Trigger: Equatable, Sendable {
        case at(Date)
        case weekly(weekday: Int, hour: Int, minute: Int)
    }
    public var id: String
    public var title: String
    public var body: String
    public var trigger: Trigger
}

/// Decides which notifications should be waiting. iOS keeps at most 64 per app, so the routine comes first,
/// then mornings, then the soonest to-dos.
public enum NotificationPlan {
    public static let limit = 64
    public static let runPrefix = "run."
    public static let morningPrefix = "morning."
    public static let todoPrefix = "todo."

    public static func make(for data: AppData, now: Date, calendar: Calendar) -> [PlannedNotification] {
        var plan: [PlannedNotification] = []

        if let run = data.run, !run.isOver {
            for (task, start) in run.upcoming.prefix(24) where start > now {
                plan.append(.init(id: runPrefix + task.id.uuidString, title: task.name, body: "\(task.minutes) min, starting now.", trigger: .at(start)))
            }
            if run.expectedEnd > now {
                plan.append(.init(id: runPrefix + "end", title: "Morning done", body: "That was the last task.", trigger: .at(run.expectedEnd)))
            }
        }

        if data.morning.reminds {
            for weekday in 1...7 {
                let tasks = data.tasks.filter { $0.weekdays.contains(weekday) }
                guard let first = tasks.first else { continue }
                let minutes = tasks.reduce(0) { $0 + $1.minutes }
                plan.append(.init(id: morningPrefix + String(weekday), title: "Good morning",
                                  body: "\(first.name) is first. \(minutes) min in all. Tap to start.",
                                  trigger: .weekly(weekday: weekday, hour: data.morning.minutes / 60, minute: data.morning.minutes % 60)))
            }
        }

        let reminders = data.todos
            .flatMap { item in item.upcomingReminders(now: now, calendar: calendar).enumerated().map { (item: item, turn: $0.offset, date: $0.element) } }
            .sorted { $0.date < $1.date }
        for reminder in reminders.prefix(max(0, limit - plan.count)) {
            plan.append(.init(id: "\(todoPrefix)\(reminder.item.id.uuidString).\(reminder.turn)", title: reminder.item.title,
                              body: reminder.item.notes, trigger: .at(reminder.date)))
        }
        return plan
    }
}
