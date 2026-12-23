import Foundation

/// What a routine task is: a plain timed task, or a water task that also counts bottles.
public enum TaskKind: Codable, Hashable, Sendable {
    case timed
    case water(bottleML: Int, goal: Int)
}

public struct RoutineTask: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var minutes: Int
    public var kind: TaskKind
    /// Calendar weekdays, 1 (Sunday) to 7 (Saturday).
    public var weekdays: Set<Int>
    /// Its line in the Obsidian vault.
    public var vaultID: String?
    /// The profile it belongs to. Nil is the main one.
    public var profileID: UUID?

    public static let everyDay = Set(1...7)

    public init(id: UUID = UUID(), name: String, symbol: String, minutes: Int, kind: TaskKind = .timed, weekdays: Set<Int> = RoutineTask.everyDay) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.minutes = max(1, minutes)
        self.kind = kind
        self.weekdays = weekdays
    }

    public var duration: TimeInterval { TimeInterval(max(1, minutes) * 60) }
}

/// One morning in progress. It is driven by the clock: `catchUp` moves through every task whose time is up,
/// so the run is right even after the app was closed for a while.
public struct RoutineRun: Codable, Equatable, Sendable {
    public private(set) var tasks: [RoutineTask]
    public private(set) var index: Int
    public private(set) var startedAt: Date
    public private(set) var endsAt: Date
    public private(set) var finished: Set<UUID>
    /// The current task was finished early and its remaining time is free time.
    public private(set) var isResting: Bool
    public private(set) var endedAt: Date?

    public init?(tasks: [RoutineTask], now: Date) {
        guard let first = tasks.first else { return nil }
        self.tasks = tasks
        index = 0
        startedAt = now
        endsAt = now.addingTimeInterval(first.duration)
        finished = []
        isResting = false
    }

    public var isOver: Bool { endedAt != nil }
    public var current: RoutineTask { tasks[index] }
    public var next: RoutineTask? { index + 1 < tasks.count ? tasks[index + 1] : nil }

    public func remaining(at now: Date) -> TimeInterval { isOver ? 0 : max(0, endsAt.timeIntervalSince(now)) }

    /// How much of the current task's time has passed, 0 to 1.
    public func progress(at now: Date) -> Double {
        if isOver { return 1 }
        let total = endsAt.timeIntervalSince(startedAt)
        guard total > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(startedAt) / total))
    }

    /// Starts every task whose turn has come. Returns true when something changed.
    @discardableResult
    public mutating func catchUp(to now: Date) -> Bool {
        var changed = false
        while !isOver, now >= endsAt {
            advance(at: endsAt)
            changed = true
        }
        return changed
    }

    /// Marks a task done. The id guards against a tap that lands just after the next task started.
    public mutating func markDone(_ id: UUID, at now: Date) {
        catchUp(to: now)
        guard !isOver, !isResting, current.id == id else { return }
        finished.insert(id)
        if next == nil { endedAt = now } else { isResting = true }
    }

    /// Leaves the given task (skipped, or done early) and starts the next one now.
    public mutating func startNext(after id: UUID, at now: Date) {
        catchUp(to: now)
        guard !isOver, current.id == id else { return }
        advance(at: now)
    }

    public mutating func addMinute(to id: UUID, at now: Date) {
        catchUp(to: now)
        guard !isOver, !isResting, current.id == id else { return }
        endsAt = endsAt.addingTimeInterval(60)
    }

    /// Adds a task to the end of a run that is still going.
    public mutating func append(_ task: RoutineTask) {
        guard !isOver else { return }
        tasks.append(task)
    }

    /// The tasks still to come, with the time each will start if nothing changes.
    public var upcoming: [(task: RoutineTask, start: Date)] {
        guard !isOver else { return [] }
        var start = endsAt
        return tasks.dropFirst(index + 1).map { task in
            defer { start = start.addingTimeInterval(task.duration) }
            return (task, start)
        }
    }

    /// When the whole run will end if nothing changes.
    public var expectedEnd: Date {
        endedAt ?? tasks.dropFirst(index + 1).reduce(endsAt) { $0.addingTimeInterval($1.duration) }
    }

    private mutating func advance(at time: Date) {
        isResting = false
        guard let following = next else {
            endedAt = time
            return
        }
        index += 1
        startedAt = time
        endsAt = time.addingTimeInterval(following.duration)
    }
}
