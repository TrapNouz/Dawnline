import Foundation

/// A quick task that is over, for the history of Quick.
public struct QuickRecord: Identifiable, Codable, Equatable, Sendable {
    /// The days and the number of them that are kept.
    public static let days = 30
    static let most = 200

    public let id: UUID
    public let name: String
    public let symbol: String
    /// The length it had. It starts again with that.
    public let minutes: Int
    /// When it was ticked, or when its time was up.
    public let ended: Date
    /// How long it ran.
    public let seconds: Int
    public let isDone: Bool

    /// Without a time of its own, it ran until its time was up.
    init(_ task: QuickTask, doneAt: Date? = nil) {
        (id, name, symbol, isDone) = (task.id, task.name, task.symbol, doneAt != nil)
        minutes = max(1, Int((task.end.timeIntervalSince(task.start) / 60).rounded()))
        ended = doneAt ?? task.end
        seconds = max(0, Int(min(ended, task.end).timeIntervalSince(task.start).rounded()))
    }

    /// "25 sec", "3 min" or "1 h 10 min"
    public var lengthText: String { seconds < 60 ? "\(seconds) sec" : QuickTask.text(Int((Double(seconds) / 60).rounded())) }
}

public struct QuickDay: Identifiable, Equatable, Sendable {
    public let day: Date
    public var records: [QuickRecord]
    public var id: Date { day }
}

extension AppData {
    /// All that are over, the last one first. One whose time is up is in here as soon as it has left the page, although its reminder can bring it back for an hour.
    public func quickHistory(at now: Date) -> [QuickRecord] {
        (quickRecords + quick.filter { !$0.isInSight(at: now) }.map { QuickRecord($0) }).sorted { $0.ended > $1.ended }
    }

    public func quickDays(at now: Date, calendar: Calendar) -> [QuickDay] {
        var days: [QuickDay] = []
        for record in quickHistory(at: now) {
            let day = calendar.startOfDay(for: record.ended)
            if days.last?.day == day { days[days.count - 1].records.append(record) } else { days.append(QuickDay(day: day, records: [record])) }
        }
        return days
    }

    /// Ticked. One that is only stopped is not in the history: it was never done.
    public mutating func finishQuick(_ id: UUID, now: Date) {
        guard let task = quick.first(where: { $0.id == id }) else { return }
        removeQuick(id)
        quickRecords.append(QuickRecord(task, doneAt: now))
    }

    public mutating func removeFromQuickHistory(_ id: UUID, now: Date) {
        quickRecords.removeAll { $0.id == id }
        quick.removeAll { $0.id == id && !$0.isInSight(at: now) }
    }

    /// What still runs stays.
    public mutating func clearQuickHistory(now: Date) {
        quickRecords = []
        quick.removeAll { !$0.isInSight(at: now) }
    }

    /// Lets go of tasks that are long over, and of what is too old for the history. True when something changed.
    mutating func forgetQuick(now: Date) -> Bool {
        let before = (quick.count, quickRecords.count)
        quickRecords += quick.filter { now >= $0.end.addingTimeInterval(QuickTask.kept) }.map { QuickRecord($0) }
        quick.removeAll { now >= $0.end.addingTimeInterval(QuickTask.kept) }
        quickRecords.removeAll { now.timeIntervalSince($0.ended) > Double(QuickRecord.days) * 86_400 }
        if quickRecords.count > QuickRecord.most { quickRecords = Array(quickRecords.sorted { $0.ended < $1.ended }.suffix(QuickRecord.most)) }
        return before != (quick.count, quickRecords.count)
    }
}
