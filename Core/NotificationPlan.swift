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
    public static let repeatMinutes = 2
    /// An hour's worth. iOS has no "until opened", so each one is planned ahead.
    static let repeatCount = 30
    /// To-dos that keep their place when mornings need the room.
    static let keptForTodos = 16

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

        let reminders = data.todos
            .flatMap { item in item.upcomingReminders(now: now, calendar: calendar).enumerated().map { (item: item, turn: $0.offset, date: $0.element) } }
            .sorted { $0.date < $1.date }

        plan += mornings(for: data, now: now, calendar: calendar)
        if data.morning.reminds, data.morning.repeats {
            let room = limit - plan.count - min(reminders.count, keptForTodos)
            plan += repeats(for: data, now: now, calendar: calendar).prefix(max(0, room))
        }

        for reminder in reminders.prefix(max(0, limit - plan.count)) {
            plan.append(.init(id: "\(todoPrefix)\(reminder.item.id.uuidString).\(reminder.turn)", title: reminder.item.title,
                              body: reminder.item.notes, trigger: .at(reminder.date)))
        }
        return plan
    }

    /// One a week for each day with tasks, so mornings keep coming when the app is not opened for a while.
    private static func mornings(for data: AppData, now: Date, calendar: Calendar) -> [PlannedNotification] {
        guard data.morning.reminds else { return [] }
        return (1...7).compactMap { weekday in
            let tasks = data.tasks.filter { $0.weekdays.contains(weekday) }
            guard let first = tasks.first else { return nil }
            let minutes = tasks.reduce(0) { $0 + $1.minutes }
            var trigger = PlannedNotification.Trigger.weekly(weekday: weekday, hour: data.morning.minutes / 60, minute: data.morning.minutes % 60)
            // Started early today: the next one is a week from now.
            if calendar.component(.weekday, from: now) == weekday, data.morningIsAnswered(at: now, calendar: calendar),
               let start = data.morningStart(on: now, calendar: calendar), start > now, let next = calendar.date(byAdding: .day, value: 7, to: start) {
                trigger = .at(next)
            }
            return .init(id: morningPrefix + String(weekday), title: "Time for your routine", body: "\(first.name) is first. \(minutes) min in all. Tap to start.", trigger: trigger)
        }
    }

    /// Every two minutes after the start time, for an hour. The next two mornings, in case the app is not opened on the first.
    private static func repeats(for data: AppData, now: Date, calendar: Calendar) -> [PlannedNotification] {
        let today = calendar.startOfDay(for: now), isAnswered = data.morningIsAnswered(at: now, calendar: calendar)
        let days = (isAnswered ? 1 : 0)...7
        let starts = days.compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.compactMap { data.morningStart(on: $0, calendar: calendar) }
            .filter { $0.addingTimeInterval(Double(repeatCount * repeatMinutes) * 60) > now }
        return starts.prefix(2).flatMap { start in
            let date = calendar.dateComponents([.year, .month, .day], from: start), first = data.tasks(on: start, calendar: calendar).first?.name ?? ""
            return (1...repeatCount).compactMap { turn -> PlannedNotification? in
                let time = start.addingTimeInterval(Double(turn * repeatMinutes) * 60)
                guard time > now else { return nil }
                return .init(id: "\(morningPrefix)\(date.year ?? 0)-\(date.month ?? 0)-\(date.day ?? 0).\(turn)", title: "Your routine is waiting",
                             body: "\(first) is first. It starts when you open Dawnline.", trigger: .at(time))
            }
        }
    }
}
