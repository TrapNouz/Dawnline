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
/// then quick tasks, then mornings, then the soonest to-dos.
public enum NotificationPlan {
    public static let limit = 64
    public static let runPrefix = "run."
    public static let pausedPrefix = "run.paused."
    public static let morningPrefix = "morning."
    public static let todoPrefix = "todo."
    public static let quickPrefix = "quick."
    public static let trackPrefix = "track."
    public static let repeatMinutes = 2
    public static let pausedMinutes = 5
    /// Two hours' worth. After that the routine was probably forgotten on purpose.
    static let pausedCount = 24
    /// The most a routine that is going plans ahead. More follow whenever the app is open.
    static let runCount = 30
    /// The next ones of all quick tasks together.
    static let quickCount = 16
    private static let title = "Your routine is starting"
    /// An hour's worth. iOS has no "until opened", so each one is planned ahead.
    static let repeatCount = 30
    /// To-dos that keep their place when mornings need the room.
    static let keptForTodos = 16

    /// What Dawnline can hear right now. When it sleeps at the start of a hands-free task, the notification asks to open it.
    public enum Hearing: Equatable, Sendable {
        /// There is no microphone for it.
        case never
        case asleep
        /// The microphone is open for this task.
        case ready(UUID)
    }

    public static func make(for data: AppData, now: Date, calendar: Calendar, hearing: Hearing = .never) -> [PlannedNotification] {
        var plan: [PlannedNotification] = []

        if let run = data.run, !run.isOver {
            if run.isPaused {
                if data.running.remindsWhenPaused { plan += pauses(of: run, now: now) }
            } else {
                plan += steps(of: run, now: now, hearing: hearing).prefix(runCount)
            }
        }

        plan += quick(for: data, now: now)
        if let track = data.track, let task = data.tasks.first(where: { $0.id == track.task }), let date = track.reminder(for: task), date > now {
            plan.append(.init(id: trackPrefix + "still", title: "Still doing \(task.name)?", body: "Its time is being tracked. Tap when you are done.", trigger: .at(date)))
        }

        let reminders = data.todos
            .flatMap { item in item.upcomingReminders(now: now, calendar: calendar).enumerated().map { (item: item, turn: $0.offset, date: $0.element) } }
            .sorted { $0.date < $1.date }

        plan += soonest(mornings(for: data, now: now, calendar: calendar), limit - plan.count - min(reminders.count, keptForTodos), now: now, calendar: calendar)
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

    /// The end of each task, and the start of the next one after its cooldown.
    private static func steps(of run: RoutineRun, now: Date, hearing: Hearing) -> [PlannedNotification] {
        var plan: [PlannedNotification] = []
        var last = run.current, end = run.isResting ? nil : run.endsAt
        for (task, start) in run.upcoming {
            let rest = run.cooldown(after: last)
            if let end, rest > 0 {
                plan.append(.init(id: runPrefix + last.id.uuidString + ".over", title: "\(last.name): time is up",
                                  body: "\(task.name) starts in \(RunSettings.text(rest)).", trigger: .at(end)))
            }
            var body = "\(task.lengthText), starting now."
            if let sign = task.soundSign, hearing != .never, hearing != .ready(task.id) { body += " Open Dawnline so it can hear \(sign.name)." }
            plan.append(.init(id: runPrefix + task.id.uuidString, title: task.name, body: body, trigger: .at(start)))
            (last, end) = (task, start.addingTimeInterval(task.duration))
        }
        plan.append(.init(id: runPrefix + "end", title: "Routine finished", body: "That was the last task.", trigger: .at(run.expectedEnd)))
        return plan.filter { if case .at(let date) = $0.trigger { date > now } else { true } }
    }

    /// The next ones first, on the way and at the end.
    private static func quick(for data: AppData, now: Date) -> [PlannedNotification] {
        data.quick.flatMap { task in task.rings(after: now).map { (task: task, date: $0) } }.sorted { $0.date < $1.date }.prefix(quickCount).map { task, date in
            let left = Int((task.end.timeIntervalSince(date) / 60).rounded(.up))
            return .init(id: "\(quickPrefix)\(task.id.uuidString).\(left > 0 ? String(Int(date.timeIntervalSince(task.start) / 60)) : "end")", title: task.name,
                         body: left > 0 ? "\(QuickTask.text(left)) left." : "Time is up.", trigger: .at(date))
        }
    }

    /// The quick task a notification is about.
    public static func quickTask(in id: String) -> UUID? {
        guard id.hasPrefix(quickPrefix) else { return nil }
        return UUID(uuidString: String(id.dropFirst(quickPrefix.count).prefix(36)))
    }

    /// Every five minutes until the routine goes on.
    private static func pauses(of run: RoutineRun, now: Date) -> [PlannedNotification] {
        guard let paused = run.pausedAt else { return [] }
        let left = Int((run.remaining(at: paused) / 60).rounded(.up))
        let body = run.isResting ? "\(run.next?.name ?? run.current.name) is next. Tap to go on." : "\(left) min left for \(run.current.name). Tap to go on."
        return (1...pausedCount).compactMap { turn in
            let time = paused.addingTimeInterval(Double(turn * pausedMinutes) * 60)
            return time > now ? .init(id: "\(pausedPrefix)\(turn)", title: "Your routine is paused", body: body, trigger: .at(time)) : nil
        }
    }

    /// One a week for each day with tasks, so routines keep coming when the app is not opened for a while.
    /// A weekday with an exception soon gets its dates one by one instead, since a weekly one can't skip a week.
    private static func mornings(for data: AppData, now: Date, calendar: Calendar) -> [PlannedNotification] {
        let today = calendar.startOfDay(for: now)
        func note(_ routine: DayRoutine, _ tasks: [RoutineTask], _ id: String, _ trigger: PlannedNotification.Trigger) -> PlannedNotification {
            .init(id: prefix(of: routine) + id, title: title(of: routine, in: data), body: "\(tasks[0].name) is first. \(data.minutes(of: tasks)) min in all. Tap to start.", trigger: trigger)
        }

        return (0..<7).flatMap { offset -> [PlannedNotification] in
            let days = (0...4).compactMap { calendar.date(byAdding: .day, value: offset + $0 * 7, to: today) }
            guard let first = days.first else { return [] }
            let weekday = calendar.component(.weekday, from: first), usual = data.usualProfile(weekday: weekday)
            /// Started early today.
            func skipsToday(_ routine: DayRoutine) -> Bool {
                offset == 0 && data.isAnswered(routine, at: now, calendar: calendar) && data.start(of: routine, on: today, calendar: calendar).map { $0 > now } ?? false
            }
            func oneByOne(_ day: Date, _ week: Int, _ routines: [DayRoutine]) -> [PlannedNotification] {
                routines.compactMap { routine in
                    guard !(week == 0 && skipsToday(routine)), let start = data.start(of: routine, on: day, calendar: calendar), start > now else { return nil }
                    return note(routine, data.tasks(in: routine.id, on: day, calendar: calendar), "\(weekday).\(week)", .at(start))
                }
            }
            // Another profile on a date.
            if let last = days.dropLast().lastIndex(where: { data.profile(on: $0, calendar: calendar).id != usual.id }) {
                return days[...(last + 1)].enumerated().flatMap { week, day in oneByOne(day, week, data.routines(on: day, calendar: calendar)) }
            }
            return data.routines(in: usual.id).flatMap { routine -> [PlannedNotification] in
                if skipsToday(routine) { return days[...1].enumerated().flatMap { week, day in oneByOne(day, week, [routine]) } }
                let tasks = data.tasks(in: routine.id, on: first, calendar: calendar)
                guard let minutes = routine.minutes, !tasks.isEmpty else { return [] }
                return [note(routine, tasks, String(weekday), .weekly(weekday: weekday, hour: minutes / 60, minute: minutes % 60))]
            }
        }
    }

    /// The soonest ones when there are more than fit. The others follow the next time the app is open.
    private static func soonest(_ plan: [PlannedNotification], _ count: Int, now: Date, calendar: Calendar) -> [PlannedNotification] {
        guard plan.count > count else { return plan }
        return plan.map { item -> (item: PlannedNotification, date: Date) in
            switch item.trigger {
            case .at(let date): (item, date)
            case .weekly(let weekday, let hour, let minute):
                (item, calendar.nextDate(after: now, matching: DateComponents(hour: hour, minute: minute, weekday: weekday), matchingPolicy: .nextTime) ?? .distantFuture)
            }
        }
        .sorted { $0.date < $1.date }.prefix(max(0, count)).map(\.item)
    }

    /// The first routine of a profile needs no name in it.
    private static func prefix(of routine: DayRoutine) -> String { routine.isFirst ? morningPrefix : "\(morningPrefix)\(routine.id.uuidString)." }
    private static func title(of routine: DayRoutine, in data: AppData) -> String {
        data.hasSeveralRoutines(in: routine.profile) ? "\(routine.fullName) is starting" : title
    }

    /// The routine a notification is about. Nil for the one that begins the day.
    public static func routine(in id: String) -> UUID? {
        guard id.hasPrefix(morningPrefix) else { return nil }
        return UUID(uuidString: String(id.dropFirst(morningPrefix.count).prefix(36)))
    }

    /// Every two minutes after the start time, for an hour. The next two routines, in case the app is not opened for the first.
    private static func repeats(for data: AppData, now: Date, calendar: Calendar) -> [PlannedNotification] {
        let today = calendar.startOfDay(for: now)
        let starts = (0...7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.enumerated().flatMap { offset, day in
            data.routines(on: day, calendar: calendar).compactMap { routine -> (routine: DayRoutine, start: Date)? in
                if offset == 0, data.isAnswered(routine, at: now, calendar: calendar) { return nil }
                return data.start(of: routine, on: day, calendar: calendar).map { (routine, $0) }
            }
        }
        .filter { $0.start.addingTimeInterval(Double(repeatCount * repeatMinutes) * 60) > now }
        return starts.prefix(2).flatMap { routine, start in
            let date = calendar.dateComponents([.year, .month, .day], from: start), first = data.tasks(in: routine.id, on: start, calendar: calendar).first?.name ?? ""
            let title = data.hasSeveralRoutines(in: routine.profile) ? "\(routine.fullName) is waiting" : "Your routine is waiting"
            return (1...repeatCount).compactMap { turn -> PlannedNotification? in
                let time = start.addingTimeInterval(Double(turn * repeatMinutes) * 60)
                guard time > now else { return nil }
                return .init(id: "\(prefix(of: routine))\(date.year ?? 0)-\(date.month ?? 0)-\(date.day ?? 0).\(turn)", title: title,
                             body: "\(first) is first. \(data.morning.startsOnOpen ? "It starts when you open Dawnline." : "Tap to start.")", trigger: .at(time))
            }
        }
    }
}
