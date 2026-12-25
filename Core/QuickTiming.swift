import Foundation

/// When a quick task ends, the way it is chosen on its page: after some minutes, or at a time.
public struct QuickTiming: Equatable, Sendable {
    public enum Way: CaseIterable, Sendable { case length, time }

    public private(set) var way: Way
    /// For "Ends in".
    public private(set) var minutes: Int
    /// For "Ends at". Only its hour and minute count.
    public private(set) var time: Date
    /// The task that is changed, as long as nobody touched its time. It goes on as it is.
    private var same: QuickTask?
    /// The time was picked, so the minutes have to follow it.
    private var isPicked = false

    public init(_ task: QuickTask? = nil, now: Date) {
        same = task
        way = task == nil ? .length : .time
        minutes = max(1, Int(((task?.remaining(at: now) ?? 600) / 60).rounded(.up)))
        time = task?.end ?? now.addingTimeInterval(1800)
    }

    public mutating func set(minutes new: Int) { (minutes, same) = (min(QuickTask.longest, max(QuickTask.shortest, new)), nil) }
    public mutating func set(time new: Date) { (time, same, isPicked) = (new, nil, true) }

    /// The other way starts with what was chosen before. Going back and forth changes nothing.
    public mutating func change(to new: Way, now: Date, calendar: Calendar) {
        guard new != way else { return }
        let end = end(at: now, calendar: calendar)
        if new == .time {
            // A time has no seconds. Rounded up, it never comes sooner than the minutes that were chosen.
            time = same == nil ? Date(timeIntervalSinceReferenceDate: (end.timeIntervalSinceReferenceDate / 60).rounded(.up) * 60) : end
            isPicked = false
        } else if isPicked {
            minutes = min(QuickTask.longest, max(1, Int((end.timeIntervalSince(now) / 60).rounded())))
        }
        way = new
    }

    /// While its page is open the clock goes on, so everything on it follows the time.
    public func end(at now: Date, calendar: Calendar) -> Date {
        if let same { return same.end }
        return way == .length ? now.addingTimeInterval(Double(minutes) * 60) : QuickTask.next(time, after: now, calendar: calendar)
    }
    public func start(at now: Date) -> Date { same?.start ?? now }
    public func length(at now: Date, calendar: Calendar) -> Int { max(1, Int((end(at: now, calendar: calendar).timeIntervalSince(start(at: now)) / 60).rounded())) }
}
