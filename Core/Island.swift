import Foundation

/// What the Dynamic Island and the Lock Screen may show.
public struct LiveSettings: Codable, Equatable, Sendable {
    /// Whatever runs: the routine, a quick task, or a time that is being taken.
    public var showsTimers = true
    /// How many of today's tasks are still open, while nothing runs.
    public var showsLeft = false

    public init(showsTimers: Bool = true, showsLeft: Bool = false) { (self.showsTimers, self.showsLeft) = (showsTimers, showsLeft) }
}

/// The buttons in the Dynamic Island and on the Lock Screen.
public enum IslandButton: String, CaseIterable, Sendable { case done, pause, resume, next, more, use, keep }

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
        /// The routine is over, with so many of its tasks done. Stays for a moment.
        case finished(Int, of: Int)
    }

    public struct Step: Codable, Hashable, Sendable {
        public var name: String
        public var symbol: String
        public var isWater = false
        /// A cooldown.
        public var isRest = false
        public var start: Date
        public var end: Date

        /// The whole island has to fit into 4 KB, so a long name is cut.
        public init(name: String, symbol: String, isWater: Bool = false, isRest: Bool = false, start: Date, end: Date) {
            (self.name, self.symbol, self.isWater, self.isRest, self.start, self.end) = (name.count > 40 ? name.prefix(39) + "…" : name, symbol, isWater, isRest, start, max(start, end))
        }
    }

    public var kind: Kind
    /// What is going on, or the next one to do.
    public var now: Step
    /// What comes after it by itself, in the order it starts. Quick tasks: the others, in the order they end.
    public var later: [Step] = []
    /// How many tasks of the routine came before.
    public var before = 0
    /// The task its buttons are for. iOS can be a minute behind, and by then another one may have started.
    public var subject: UUID?
    /// In the one colour of that theme. Nil in the others.
    public var ink: InkTone?

    /// More would not be seen, and there is only so much room.
    public static let most = 7
    /// How long a routine that is over stays on the Lock Screen, in seconds.
    public static let goodbye = 300.0

    /// When it says something that is no longer true, unless Dawnline changes it before that.
    public var outdated: Date? {
        switch kind {
        case .task, .cooldown, .quick, .left: now.end
        case .paused, .tracking, .tracked, .finished: nil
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
    public func island(at now: Date, calendar: Calendar) -> Island? {
        var island = shown(at: now, calendar: calendar)
        if look(isDark: Sky.isDark(at: now, calendar: calendar)) == .ink { island?.ink = inkTone }
        return island
    }

    private func shown(at now: Date, calendar: Calendar) -> Island? {
        if live.showsTimers {
            if let run {
                if !run.isOver { return Island(run) }
                // Good news for the Lock Screen, if there are any.
                if let ended = run.endedAt, !run.finished.isEmpty, now < ended.addingTimeInterval(Island.goodbye) {
                    return Island(kind: .finished(run.finished.count, of: run.tasks.count), now: .init(name: "", symbol: "checkmark", start: ended, end: ended.addingTimeInterval(Island.goodbye)))
                }
            }
            if let track, let task = trackedTask { return Island(track, of: task, at: now) }
            if let quick = Island(quick.filter { !$0.isOver(at: now) }) { return quick }
        }
        return live.showsLeft ? left(at: now, calendar: calendar) : nil
    }

    /// What a button does. The island may have been drawn long before.
    public mutating func press(_ button: IslandButton, on subject: UUID? = nil, at now: Date) {
        if var run, !run.isOver {
            run.catchUp(to: now)
            switch button {
            // Without a task it is for what goes on now. In a cooldown that is the task whose time ran out right before it.
            case .done: run.markDone(subject ?? run.timeUp ?? run.current.id, at: now)
            case .pause: run.pause(at: now)
            case .resume: run.resume(at: now)
            // Never past a task that has already started by itself.
            case .next: if run.isResting { run.startNext(after: subject ?? run.current.id, at: now) }
            case .more, .use, .keep: break
            }
            self.run = run
        } else if track != nil {
            switch button {
            case .done: finishTrack(now: now)
            case .use: answerTrack(uses: true, now: now)
            case .keep: answerTrack(uses: false, now: now)
            case .pause, .resume, .next, .more: break
            }
        } else if let task = subject ?? nextQuick(at: now)?.id {
            switch button {
            // It also lands in the history.
            case .done: finishQuick(task, now: now)
            case .more: extendQuick(task, byMinutes: 5, now: now)
            case .pause, .resume, .next, .use, .keep: break
            }
        }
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
        now = run.isResting ? Step(name: "Cooldown", symbol: "cup.and.saucer.fill", isRest: true, start: run.startedAt, end: run.endsAt) : Step(task, start: run.startedAt, end: run.endsAt)
        later = run.upcoming.prefix(Self.most).map { Step($0.task, start: $0.start, end: $0.start.addingTimeInterval($0.task.duration)) }
        before = run.index + (run.isResting ? 1 : 0)
        subject = task.id
    }

    init(_ track: TimeTrack, of task: RoutineTask, at time: Date) {
        kind = track.isDone ? .tracked(usual: task.length) : .tracking(usual: task.length)
        now = Step(task, start: track.start, end: track.end ?? track.start.addingTimeInterval(task.duration))
    }

    init?(_ quick: [QuickTask]) {
        let all = quick.sorted { $0.end < $1.end }, steps = all.map { Step(name: $0.name, symbol: $0.symbol, start: $0.start, end: $0.end) }
        guard let first = steps.first else { return nil }
        kind = .quick
        now = first
        later = Array(steps.dropFirst().prefix(Self.most))
        subject = all.first?.id
    }
}

private extension Island.Step {
    init(_ task: RoutineTask, start: Date, end: Date) {
        self.init(name: task.name, symbol: task.symbol, isWater: { if case .water = task.kind { true } else { false } }(), start: start, end: end)
    }
}
