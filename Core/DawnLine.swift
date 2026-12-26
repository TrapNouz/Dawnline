import Foundation

/// How the app shows what is done.
public enum Look: String, Codable, CaseIterable, Sendable {
    /// What lies ahead is night, what is done is day.
    case dawn
    /// The sun crosses the sky, and the page below it stays the same.
    case classic
    /// Always dark, with fine lines in one colour. They rise with the time of a task.
    case ink
}

extension AppData {
    /// The theme to show right now. With "Lines at night", Original makes room for them once the sun has set.
    public func look(isDark: Bool) -> Look { look == .dawn && linesAtNight && isDark ? .ink : look }
}

/// What colour the lines of `Look.ink` have.
public enum InkTone: String, Codable, CaseIterable, Sendable { case white, gold }

/// How high the light has climbed in a routine: 0 before its first task, 1 after its last one.
public struct DawnLine: Equatable, Sendable {
    /// How high it is once each task is over.
    public let marks: [Double]

    /// Long tasks take more of the way than short ones. Each gets at least `least` of it, or several short ones could not be told apart.
    public init(lengths: [Double], least: Double = 0) {
        let lengths = lengths.map { max(0, $0) }, count = Double(lengths.count), floor = min(least, 1 / max(1, count))
        var short = Set<Int>(), shares = lengths.map { _ in 1 / max(1, count) }
        if lengths.contains(where: { $0 > 0 }) {
            while true {
                let rest = 1 - floor * Double(short.count), sum = lengths.indices.reduce(0) { short.contains($1) ? $0 : $0 + lengths[$1] }
                for index in lengths.indices { shares[index] = short.contains(index) ? floor : sum > 0 ? lengths[index] / sum * rest : 0 }
                // Room for one more short task makes the others smaller, so this may go round a few times.
                let more = lengths.indices.filter { !short.contains($0) && shares[$0] < floor - 1e-9 }
                if more.isEmpty { break }
                short.formUnion(more)
            }
        }
        var height = 0.0
        marks = shares.map { height += $0; return min(1, height) }
    }

    /// Where the light is while a task goes on. `progress` is how much of it has passed.
    public func height(task: Int, progress: Double) -> Double {
        guard marks.indices.contains(task) else { return marks.isEmpty ? 0 : 1 }
        let start = task == 0 ? 0 : marks[task - 1]
        return start + (marks[task] - start) * min(1, max(0, progress))
    }
}

extension RoutineRun {
    /// `least` is the smallest step a task can have, as a part of the whole way.
    public func dawnLine(least: Double) -> DawnLine { DawnLine(lengths: tasks.map(\.duration), least: least) }

    /// How high the light is now. It rests during a cooldown, and never goes back when the next task starts.
    public func light(at now: Date, on line: DawnLine) -> Double {
        isOver ? 1 : line.height(task: index, progress: isResting ? 1 : progress(at: now))
    }
}
