import Foundation

/// What the Dynamic Island and the Lock Screen show while Dawnline is closed.
/// Nobody can change it while the app sleeps, so everything that follows by the clock is in here with its times.
public struct Island: Codable, Hashable, Sendable {
    public enum Kind: Codable, Hashable, Sendable {
        /// Of a routine.
        case task, cooldown
        /// A routine whose clock stands still since then.
        case paused(since: Date)
        /// The quick task that ends first.
        case quick
        /// The time of a task is being taken. The routine has this many seconds for it.
        case tracking(usual: Int)
        /// It is done, and someone has to say which of both times the routine should have.
        case tracked(usual: Int)
        /// What is still open today, and what was done.
        case left(Int, done: Int)
    }

    public struct Step: Codable, Hashable, Sendable {
        public var name: String
        public var symbol: String
        public var isWater = false
        public var start: Date
        public var end: Date

        /// The whole island has to fit into 4 KB, so a long name is cut.
        init(name: String, symbol: String, isWater: Bool = false, start: Date, end: Date) {
            (self.name, self.symbol, self.isWater, self.start, self.end) = (name.count > 40 ? name.prefix(39) + "…" : name, symbol, isWater, start, max(start, end))
        }
    }

    public var kind: Kind
    /// What is going on, or the next one to do.
    public var now: Step
    /// What comes after it by itself, in the order it starts. Quick tasks: the others, in the order they end.
    public var later: [Step] = []
    /// How many tasks of the routine came before.
    public var before = 0

    /// More would not be seen, and there is only so much room.
    public static let most = 7

    /// When it says something that is no longer true, unless Dawnline changes it before that.
    public var outdated: Date? {
        switch kind {
        case .task, .cooldown, .quick: now.end
        case .left: now.end
        case .paused, .tracking, .tracked: nil
        }
    }

    /// When all of it is over.
    public var end: Date { later.map(\.end).max().map { max($0, now.end) } ?? now.end }
    /// What is left of a paused task.
    public var remaining: TimeInterval { if case .paused(let since) = kind { max(0, now.end.timeIntervalSince(since)) } else { max(0, now.end.timeIntervalSince(now.start)) } }

    /// A timer goes before the number of tasks.
    public var isTimer: Bool { if case .left = kind { false } else { true } }
}

extension AppData {
    /// Nil when there is nothing to show. One thing at a time: a routine first, then a time that is taken, then quick tasks. The number of open tasks only when nothing runs.
    public func island(at now: Date, calendar: Calendar, showsTimers: Bool, showsLeft: Bool) -> Island? {
        if showsTimers {
            if let run, !run.isOver { return Island(run) }
            if let track, let task = trackedTask { return Island(track, of: task, at: now) }
            if let quick = Island(quick.filter { !$0.isOver(at: now) }) { return quick }
        }
        return showsLeft ? left(at: now, calendar: calendar) : nil
    }

    private func left(at now: Date, calendar: Calendar) -> Island? {
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        // What is meant for today or an earlier day. One without a date only counts where the page shows it on top: outside of any folder. What is in lists does not count.
        let open = todos.filter { !$0.isDone && ($0.due.map { $0 < tomorrow } ?? ($0.folderID == nil)) }.sorted(by: TodoSections.order)
        guard let first = open.first else { return nil }
        let done = todos.count { $0.completedAt.map { $0 >= today && $0 < tomorrow } ?? false }
        return Island(kind: .left(open.count, done: done), now: .init(name: first.title, symbol: first.symbol, start: today, end: tomorrow))
    }
}

extension Island {
    init(_ run: RoutineRun) {
        let task = run.current, kind: Kind = run.pausedAt.map { .paused(since: $0) } ?? (run.isResting ? .cooldown : .task)
        self.kind = kind
        now = run.isResting ? Step(name: "Cooldown", symbol: "cup.and.saucer.fill", start: run.startedAt, end: run.endsAt) : Step(task, start: run.startedAt, end: run.endsAt)
        later = run.upcoming.prefix(Self.most).map { Step($0.task, start: $0.start, end: $0.start.addingTimeInterval($0.task.duration)) }
        before = run.index + (run.isResting ? 1 : 0)
    }

    init(_ track: TimeTrack, of task: RoutineTask, at time: Date) {
        kind = track.isDone ? .tracked(usual: task.length) : .tracking(usual: task.length)
        now = Step(task, start: track.start, end: track.end ?? track.start.addingTimeInterval(task.duration))
    }

    init?(_ quick: [QuickTask]) {
        let steps = quick.sorted { $0.end < $1.end }.map { Step(name: $0.name, symbol: $0.symbol, start: $0.start, end: $0.end) }
        guard let first = steps.first else { return nil }
        kind = .quick
        now = first
        later = Array(steps.dropFirst().prefix(Self.most))
    }
}

private extension Island.Step {
    init(_ task: RoutineTask, start: Date, end: Date) {
        self.init(name: task.name, symbol: task.symbol, isWater: { if case .water = task.kind { true } else { false } }(), start: start, end: end)
    }
}
