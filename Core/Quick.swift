import Foundation

/// A task for right now. It ends at a set time, and then it is gone.
public struct QuickTask: Identifiable, Codable, Equatable, Sendable {
    /// In minutes.
    public static let shortest = 1, longest = 24 * 60
    /// The lengths that are one tap away, in minutes.
    public static let lengths = [5, 10, 15, 30]
    /// The seconds one that is over stays in sight, to make it longer or to see what rang.
    public static let goodbye = 10.0
    /// The seconds it can still be brought back from its notification.
    static let kept = 3600.0
    static let maxName = 80
    /// Its picture when no word tells more.
    public static let symbol = "timer"

    public var id: UUID
    public private(set) var name: String
    public private(set) var symbol: String
    public private(set) var start: Date
    public private(set) var end: Date
    /// On the way, in minutes after the start. The one at the end always comes.
    public private(set) var reminders: [Int]

    public init(id: UUID = UUID(), name: String = "", symbol: String? = nil, minutes: Int, reminders: [Int] = [], now: Date) {
        self.init(id: id, name: name, symbol: symbol, end: now.addingTimeInterval(Double(minutes) * 60), reminders: reminders, now: now)
    }

    /// Without a name it is called by its length.
    public init(id: UUID = UUID(), name: String, symbol: String? = nil, end: Date, reminders: [Int] = [], now: Date) {
        let length = min(Double(Self.longest) * 60, max(Double(Self.shortest) * 60, end.timeIntervalSince(now))), name = name.tidy(Self.maxName)
        self.id = id
        self.name = name.isEmpty ? "\(Self.text(Int((length / 60).rounded()))) timer" : name
        self.symbol = symbol ?? IconCatalog.match(name) ?? Self.symbol
        start = now
        self.end = now.addingTimeInterval(length)
        self.reminders = Set(reminders).filter { $0 > 0 && Double($0) * 60 < length }.sorted()
    }

    public func remaining(at now: Date) -> TimeInterval { max(0, end.timeIntervalSince(now)) }
    /// How much of it is left, from 1 at the start to 0 at the end.
    public func part(at now: Date) -> Double {
        let length = end.timeIntervalSince(start)
        return length > 0 ? min(1, remaining(at: now) / length) : 0
    }
    public func isOver(at now: Date) -> Bool { now >= end }
    /// It says goodbye for a moment, and then it is gone.
    public func isInSight(at now: Date) -> Bool { now < end.addingTimeInterval(Self.goodbye) }

    /// More time. One that is over starts anew with it.
    public mutating func extend(byMinutes minutes: Int, now: Date) {
        if isOver(at: now) { (start, end, reminders) = (now, now, []) }
        end = min(end.addingTimeInterval(Double(max(0, minutes)) * 60), now.addingTimeInterval(Double(Self.longest) * 60))
    }

    /// When it rings from now on, on the way and at the end.
    public func rings(after now: Date) -> [Date] {
        (reminders.map { start.addingTimeInterval(Double($0) * 60) }.filter { $0 < end } + [end]).filter { $0 > now }
    }

    /// "5 min", "1 h", "1 h 30 min".
    public static func text(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        return hours == 0 ? "\(rest) min" : rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// "4:32", or "1:05:09". All of the first second still shows the full time.
    public static func clock(_ remaining: TimeInterval) -> String {
        func two(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }
        let seconds = Int(max(0, remaining).rounded(.up)), hours = seconds / 3600, minutes = seconds / 60 % 60
        return hours == 0 ? "\(minutes):\(two(seconds % 60))" : "\(hours):\(two(minutes)):\(two(seconds % 60))"
    }

    /// When it can remind on the way, in minutes after the start.
    public static func reminderChoices(for length: Int) -> [Int] {
        ([1, 2, 3, 4, 5, 10, 15, 20, 25, 30, 40, 45, 50, 60, 75, 90] + Array(stride(from: 120, to: longest, by: 60))).filter { $0 < length }
    }

    /// The free one nearest to the middle, for one more reminder.
    public static func nextReminder(for length: Int, besides taken: [Int]) -> Int? {
        reminderChoices(for: length).filter { !taken.contains($0) }.min { abs(2 * $0 - length) < abs(2 * $1 - length) }
    }

    /// The one that ends first comes first.
    public static func inOrder(_ a: QuickTask, _ b: QuickTask) -> Bool { (a.end, a.id.uuidString) < (b.end, b.id.uuidString) }

    /// The next moment with this time of day: today, or tomorrow when it has passed.
    public static func next(_ time: Date, after now: Date, calendar: Calendar) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.nextDate(after: now, matching: DateComponents(hour: parts.hour, minute: parts.minute, second: 0), matchingPolicy: .nextTime) ?? now
    }
}

extension AppData {
    /// Those in sight, the one that ends first on top.
    public func quickTasks(at now: Date) -> [QuickTask] {
        quick.filter { $0.isInSight(at: now) }.sorted(by: QuickTask.inOrder)
    }

    /// The next one to end.
    public func nextQuick(at now: Date) -> QuickTask? { quick.filter { !$0.isOver(at: now) }.min { $0.end < $1.end } }

    /// Adds it, or takes over what was changed in it.
    public mutating func save(_ task: QuickTask) {
        if let index = quick.firstIndex(where: { $0.id == task.id }) { quick[index] = task } else { quick.append(task) }
    }

    public mutating func extendQuick(_ id: UUID, byMinutes minutes: Int, now: Date) {
        guard let index = quick.firstIndex(where: { $0.id == id }) else { return }
        quick[index].extend(byMinutes: minutes, now: now)
    }

    public mutating func removeQuick(_ id: UUID) { quick.removeAll { $0.id == id } }

    /// Lets go of those that are long over. True when one went.
    mutating func forgetQuick(now: Date) -> Bool {
        let before = quick.count
        quick.removeAll { now >= $0.end.addingTimeInterval(QuickTask.kept) }
        return quick.count != before
    }
}
