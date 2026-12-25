import Foundation

/// Someone does a task of the routine while its time is taken. Afterwards the routine can use that time.
public struct TimeTrack: Codable, Equatable, Sendable {
    public let task: UUID
    public let start: Date
    /// When it was done. Then only the answer is missing.
    public private(set) var end: Date?

    public init(task: UUID, start: Date) {
        self.task = task
        self.start = start
    }

    public var isDone: Bool { end != nil }

    /// How long it took, or has taken until now, in seconds.
    public func seconds(at now: Date) -> Int { min(RoutineTask.longest, max(0, Int((end ?? now).timeIntervalSince(start).rounded(.down)))) }

    /// Someone may have forgotten it: twice the time it has in the routine, and at least ten minutes more than that.
    public func reminder(for task: RoutineTask) -> Date? {
        let after = max(task.duration * 2, task.duration + 600)
        return isDone || after >= Double(RoutineTask.longest) ? nil : start.addingTimeInterval(after)
    }

    fileprivate mutating func finish(now: Date) { if end == nil { end = max(start, now) } }

    /// Nobody does one task for longer than that, or comes back to answer after a day.
    fileprivate func isForgotten(at now: Date) -> Bool { now.timeIntervalSince(end ?? start) > (isDone ? 86_400 : Double(RoutineTask.longest)) }
}

extension AppData {
    /// The task whose time is being taken.
    public var trackedTask: RoutineTask? { track.flatMap { track in tasks.first { $0.id == track.task } } }

    public mutating func startTrack(of task: UUID, now: Date) {
        guard tasks.contains(where: { $0.id == task }) else { return }
        track = TimeTrack(task: task, start: now)
    }

    public mutating func finishTrack(now: Date) { track?.finish(now: now) }

    /// Puts the tracked time into the routine, or leaves the routine as it is.
    public mutating func answerTrack(uses: Bool, now: Date) {
        if uses, let track, let index = tasks.firstIndex(where: { $0.id == track.task }) { tasks[index].length = track.seconds(at: now) }
        track = nil
    }

    /// True when it had to go.
    mutating func forgetTrack(now: Date) -> Bool {
        guard let track, trackedTask == nil || track.isForgotten(at: now) else { return false }
        self.track = nil
        return true
    }
}
