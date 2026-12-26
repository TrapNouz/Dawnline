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
    /// Whole minutes. A time that was tracked has seconds on top of them, see `length`.
    public var minutes: Int { didSet { moreSeconds = nil } }
    private var moreSeconds: Int?
    public var kind: TaskKind
    /// Calendar weekdays, 1 (Sunday) to 7 (Saturday).
    public var weekdays: Set<Int>
    /// Its line in the Obsidian vault.
    public var vaultID: String?
    /// The routine it belongs to, see `DayRoutine`. Nil is the first one of the main profile.
    public var profileID: UUID?
    /// Seconds of cooldown between it and whatever comes next that day. Nil is the usual one.
    public var cooldown: Int?
    /// It ends by itself once its sound stops, see `HandsFree`. Nil is off, and is not written into the file.
    private var handsFree: Bool?
    public var isHandsFree: Bool {
        get { handsFree ?? false }
        set { handsFree = newValue ? true : nil }
    }

    public static let everyDay = Set(1...7)

    public init(id: UUID = UUID(), name: String, symbol: String, minutes: Int, kind: TaskKind = .timed, weekdays: Set<Int> = RoutineTask.everyDay) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.minutes = max(1, minutes)
        self.kind = kind
        self.weekdays = weekdays
    }

    public static let shortest = 5, longest = 180 * 60

    /// How long it takes, in seconds.
    public var length: Int {
        get {
            let all = minutes * 60 + (moreSeconds ?? 0)
            return all > 0 ? all : 60
        }
        set {
            let all = min(Self.longest, max(Self.shortest, newValue))
            minutes = all / 60
            moreSeconds = all % 60 == 0 ? nil : all % 60
        }
    }
    public var duration: TimeInterval { TimeInterval(length) }
    /// "10 min", or "7 min 32 sec" once it was tracked.
    public var lengthText: String { RunSettings.text(length) }

    /// A time of one's own, down to the second. What is too short or too long becomes the next one that is possible.
    public static func length(minutes: Int, seconds: Int, upTo most: Int = longest) -> Int { min(most, max(shortest, minutes * 60 + seconds)) }

    /// The next whole minute above or below a time, for plus and minus. A tracked time loses its seconds there.
    public static func wholeMinute(from length: Int, up: Bool) -> Int {
        min(longest, max(60, up ? (length / 60 + 1) * 60 : (length - 1) / 60 * 60))
    }
}

/// How a routine goes from one task to the next.
public struct RunSettings: Codable, Equatable, Sendable {
    /// The usual cooldown between two tasks, in seconds. None at 0. A task can have its own.
    public var cooldown = 60
    /// A paused routine sends a notification every few minutes.
    public var remindsWhenPaused = true

    /// What can be chosen, in seconds. The one that is set is always among them.
    public static func choices(with current: Int = 0) -> [Int] {
        let usual = [10, 20, 30, 45] + [1, 2, 3, 4, 5, 10, 15, 20, 30].map { $0 * 60 }
        return current <= 0 || usual.contains(current) ? usual : (usual + [current]).sorted()
    }

    public init(cooldown: Int = 60, remindsWhenPaused: Bool = true) {
        self.cooldown = cooldown
        self.remindsWhenPaused = remindsWhenPaused
    }

    /// "30 sec", "5 min" or "1 min 30 sec"
    public static func text(_ seconds: Int) -> String {
        let minutes = seconds / 60, rest = seconds % 60
        return minutes == 0 ? "\(rest) sec" : rest == 0 ? "\(minutes) min" : "\(minutes) min \(rest) sec"
    }
}

/// One morning in progress. It is driven by the clock: `catchUp` moves through every task and cooldown whose time is up,
/// so the run is right even after the app was closed for a while.
public struct RoutineRun: Codable, Equatable, Sendable {
    public private(set) var tasks: [RoutineTask]
    public private(set) var index: Int
    /// When the current task or cooldown started and will end.
    public private(set) var startedAt: Date
    public private(set) var endsAt: Date
    public private(set) var finished: Set<UUID>
    /// How long each task went on, without pauses. Only for those that were done or ran out of time.
    public private(set) var ran: [UUID: TimeInterval] = [:]
    /// The task that just ran out of time. Until the next one starts, it can still be marked done.
    public private(set) var timeUp: UUID?
    /// The current task is over, and the cooldown before the next one is running.
    public private(set) var isResting: Bool
    /// Seconds between two tasks, for those that have no cooldown of their own.
    public var cooldown: Int
    public private(set) var endedAt: Date?
    /// While it is paused, no time passes for the run.
    public private(set) var pausedAt: Date?

    public init?(tasks: [RoutineTask], cooldown: Int = 0, now: Date) {
        guard let first = tasks.first else { return nil }
        self.tasks = tasks
        index = 0
        startedAt = now
        endsAt = now.addingTimeInterval(first.duration)
        finished = []
        isResting = false
        self.cooldown = max(0, cooldown)
    }

    /// Written out so that a run saved before cooldowns existed still opens.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        tasks = try values.decode([RoutineTask].self, forKey: .tasks)
        index = try values.decode(Int.self, forKey: .index)
        startedAt = try values.decode(Date.self, forKey: .startedAt)
        endsAt = try values.decode(Date.self, forKey: .endsAt)
        finished = try values.decode(Set<UUID>.self, forKey: .finished)
        ran = try values.decodeIfPresent([UUID: TimeInterval].self, forKey: .ran) ?? [:]
        timeUp = try values.decodeIfPresent(UUID.self, forKey: .timeUp)
        isResting = try values.decode(Bool.self, forKey: .isResting)
        cooldown = try values.decodeIfPresent(Int.self, forKey: .cooldown) ?? RunSettings().cooldown
        endedAt = try values.decodeIfPresent(Date.self, forKey: .endedAt)
        pausedAt = try values.decodeIfPresent(Date.self, forKey: .pausedAt)
    }

    public var isOver: Bool { endedAt != nil }
    public var isPaused: Bool { pausedAt != nil }
    public var current: RoutineTask { tasks[index] }
    public var next: RoutineTask? { index + 1 < tasks.count ? tasks[index + 1] : nil }
    /// In seconds.
    public func cooldown(after task: RoutineTask) -> Int { max(0, task.cooldown ?? cooldown) }

    /// When the current task started. Nil once it was done or skipped.
    var taskStart: Date? {
        if let timeUp { return (endedAt ?? startedAt).addingTimeInterval(-(ran[timeUp] ?? 0)) }
        return isOver || isResting ? nil : startedAt
    }

    public func remaining(at now: Date) -> TimeInterval { isOver ? 0 : max(0, endsAt.timeIntervalSince(pausedAt ?? now)) }

    /// How long the pause has lasted so far.
    public func pauseLength(at now: Date) -> TimeInterval { pausedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0 }

    /// How much of the current task's or cooldown's time has passed, 0 to 1.
    public func progress(at now: Date) -> Double {
        if isOver { return 1 }
        let total = endsAt.timeIntervalSince(startedAt)
        guard total > 0 else { return 1 }
        return min(1, max(0, (pausedAt ?? now).timeIntervalSince(startedAt) / total))
    }

    /// Starts every task and cooldown whose turn has come. Returns true when something changed.
    @discardableResult
    public mutating func catchUp(to now: Date) -> Bool {
        var changed = false
        while !isOver, !isPaused, now >= endsAt {
            if isResting {
                advance(at: endsAt)
            } else {
                timeUp = current.id
                ran[current.id] = endsAt.timeIntervalSince(startedAt)
                leave(at: endsAt)
            }
            changed = true
        }
        return changed
    }

    /// Stops the clock until `resume`.
    public mutating func pause(at now: Date) {
        catchUp(to: now)
        guard !isOver, !isPaused else { return }
        pausedAt = now
    }

    /// Goes on with exactly the time that was left.
    public mutating func resume(at now: Date) {
        let length = pauseLength(at: now)
        guard isPaused else { return }
        pausedAt = nil
        startedAt = startedAt.addingTimeInterval(length)
        endsAt = endsAt.addingTimeInterval(length)
    }

    /// Marks a task done. What is left of its time is gone; the cooldown starts now. If its time just ran out, the cooldown goes on.
    /// The id guards against a tap that lands just after the next task started: it counts for the one it was meant for.
    public mutating func markDone(_ id: UUID, at now: Date) {
        catchUp(to: now)
        if timeUp == id {
            finished.insert(id)
            timeUp = nil
            return
        }
        // A tap that comes late, such as on the Lock Screen: its time ran out, and the next one has started by now.
        if ran[id] != nil, tasks.prefix(index).contains(where: { $0.id == id }) {
            finished.insert(id)
            return
        }
        guard !isOver, !isPaused, !isResting, current.id == id else { return }
        finished.insert(id)
        ran[id] = max(0, now.timeIntervalSince(startedAt))
        leave(at: now)
    }

    /// Leaves the given task (skipped) or the cooldown after it, and starts the next one now.
    public mutating func startNext(after id: UUID, at now: Date) {
        catchUp(to: now)
        guard !isOver, !isPaused, current.id == id else { return }
        advance(at: now)
    }

    /// A minute more for the task, or for the cooldown after it.
    public mutating func addMinute(to id: UUID, at now: Date) {
        catchUp(to: now)
        guard !isOver, !isPaused, current.id == id else { return }
        endsAt = endsAt.addingTimeInterval(60)
    }

    /// Adds a task to the end of a run that is still going.
    public mutating func append(_ task: RoutineTask) {
        guard !isOver else { return }
        tasks.append(task)
    }

    /// Counts from the next cooldown on: one that is running goes on as it is.
    mutating func setCooldown(_ seconds: Int?, after id: UUID) {
        for place in tasks.indices where tasks[place].id == id { tasks[place].cooldown = seconds }
    }

    /// The tasks still to come, with the time each will start if nothing changes.
    public var upcoming: [(task: RoutineTask, start: Date)] {
        guard !isOver else { return [] }
        var start = isResting ? endsAt : endsAt.addingTimeInterval(TimeInterval(cooldown(after: current)))
        return tasks.dropFirst(index + 1).map { task in
            defer { start = start.addingTimeInterval(task.duration + TimeInterval(cooldown(after: task))) }
            return (task, start)
        }
    }

    /// When the whole run will end if nothing changes.
    public var expectedEnd: Date {
        endedAt ?? upcoming.last.map { $0.start.addingTimeInterval($0.task.duration) } ?? endsAt
    }

    /// The current task is over: on to the cooldown, or straight on when there is none.
    private mutating func leave(at time: Date) {
        let rest = cooldown(after: current)
        guard next != nil, rest > 0 else {
            // The next task starts at once, so there is no moment to confirm this one.
            if next != nil { timeUp = nil }
            return advance(at: time)
        }
        isResting = true
        startedAt = time
        endsAt = time.addingTimeInterval(TimeInterval(rest))
    }

    private mutating func advance(at time: Date) {
        isResting = false
        guard let following = next else {
            endedAt = time
            return
        }
        timeUp = nil
        index += 1
        startedAt = time
        endsAt = time.addingTimeInterval(following.duration)
    }
}
