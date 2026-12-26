import Foundation
import Testing
@testable import DawnlineCore

@Suite struct QuickHistoryTests {
    private let calendar = { var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return calendar }()
    /// Friday, 14:00.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 14))! }
    private func at(_ minutes: Double) -> Date { now.addingTimeInterval(minutes * 60) }

    @Test func aTickedOneIsInTheHistory() throws {
        var data = AppData()
        let tea = QuickTask(name: "Tea", minutes: 5, now: now), stopped = QuickTask(name: "Stopped", minutes: 5, now: now)
        data.save(tea)
        data.save(stopped)
        #expect(data.quickHistory(at: at(1)).isEmpty, "nothing is over yet")
        data.finishQuick(tea.id, now: at(3))
        data.removeQuick(stopped.id)
        let record = try #require(data.quickHistory(at: at(3)).first)
        #expect(data.quick.isEmpty && data.quickHistory(at: at(3)).count == 1, "what was stopped was never done")
        #expect(record.name == "Tea" && record.symbol == tea.symbol && record.minutes == 5 && record.isDone && record.ended == at(3))
        #expect(record.seconds == 180 && record.lengthText == "3 min")
        data.finishQuick(tea.id, now: at(4))
        #expect(data.quickHistory(at: at(4)).count == 1)
    }

    @Test func oneWhoseTimeIsUpComesInByItself() throws {
        var data = AppData()
        let tea = QuickTask(name: "Tea", minutes: 5, now: now)
        data.save(tea)
        #expect(data.quickHistory(at: at(5)).isEmpty, "it still says goodbye on the page")
        let record = try #require(data.quickHistory(at: at(6)).first)
        #expect(!record.isDone && record.ended == at(5) && record.lengthText == "5 min")
        // Its reminder can bring it back for an hour. Then it runs again, and is not over.
        var more = data
        more.extendQuick(tea.id, byMinutes: 5, now: at(20))
        #expect(more.quickHistory(at: at(21)).isEmpty && more.quickTasks(at: at(21)).count == 1)
        // After that it is only in the history.
        _ = data.refresh(now: at(70), calendar: calendar)
        #expect(data.quick.isEmpty && data.quickHistory(at: at(70)) == [record])
    }

    @Test func tickedAfterItsTimeWasUp() throws {
        var data = AppData()
        let tea = QuickTask(name: "Tea", minutes: 5, now: now), short = QuickTask(name: "Short", minutes: 5, now: now)
        data.save(tea)
        data.save(short)
        data.finishQuick(tea.id, now: at(7))
        data.finishQuick(short.id, now: at(0.4))
        let all = data.quickHistory(at: at(8))
        #expect(all.map(\.name) == ["Tea", "Short"], "the last one first")
        #expect(all[0].isDone && all[0].seconds == 300 && all[0].ended == at(7))
        #expect(all[1].lengthText == "24 sec")
    }

    @Test func dayByDay() {
        var data = AppData()
        for (name, start) in [("Today", -60.0), ("Also today", -500), ("Yesterday", -1200), ("Last week", -7 * 1440)] {
            let task = QuickTask(name: name, minutes: 10, now: at(start))
            data.save(task)
            data.finishQuick(task.id, now: at(start + 5))
        }
        let days = data.quickDays(at: now, calendar: calendar)
        #expect(days.map { $0.records.map(\.name) } == [["Today", "Also today"], ["Yesterday"], ["Last week"]])
        #expect(days.map(\.day) == [0, -1, -7].map { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now))! })
    }

    @Test func onlyThirtyDaysAndTwoHundred() {
        var data = AppData()
        for step in 0..<260 {
            let task = QuickTask(name: "\(step)", minutes: 1, now: at(Double(-step) * 60))
            data.save(task)
            data.finishQuick(task.id, now: at(Double(-step) * 60 + 1))
        }
        let isTidied = data.refresh(now: at(5), calendar: calendar)
        #expect(isTidied)
        #expect(data.quickHistory(at: at(5)).count == 200 && data.quickHistory(at: at(5)).first?.name == "0" && data.quickHistory(at: at(5)).last?.name == "199")
        let isAgain = data.refresh(now: at(6), calendar: calendar)
        #expect(!isAgain, "nothing more to tidy up")
        _ = data.refresh(now: at(26 * 1440), calendar: calendar)
        #expect(data.quickHistory(at: at(26 * 1440)).allSatisfy { at(26 * 1440).timeIntervalSince($0.ended) <= 30 * 86_400 })
        _ = data.refresh(now: at(40 * 1440), calendar: calendar)
        #expect(data.quickHistory(at: at(40 * 1440)).isEmpty)
    }

    @Test func deletingAndClearing() {
        var data = AppData()
        let done = QuickTask(name: "Done", minutes: 5, now: at(-90)), over = QuickTask(name: "Over", minutes: 5, now: at(-30)), runs = QuickTask(name: "Runs", minutes: 30, now: at(-3))
        for task in [done, over, runs] { data.save(task) }
        data.finishQuick(done.id, now: at(-88))
        #expect(data.quickHistory(at: now).map(\.name) == ["Over", "Done"])
        var one = data
        one.removeFromQuickHistory(over.id, now: now)
        one.removeFromQuickHistory(runs.id, now: now)
        #expect(one.quickHistory(at: now).map(\.name) == ["Done"] && one.quick.map(\.id) == [runs.id], "what runs is not in the history")
        data.clearQuickHistory(now: now)
        #expect(data.quickHistory(at: now).isEmpty && data.quick.map(\.id) == [runs.id])
    }

    @Test func itIsSavedAndOldFilesStillOpen() throws {
        var data = AppData()
        let tea = QuickTask(name: "Tea", minutes: 5, now: now)
        data.save(tea)
        data.finishQuick(tea.id, now: at(3))
        let file = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: file).quickHistory(at: at(4)) == data.quickHistory(at: at(4)))
        var old = try #require(JSONSerialization.jsonObject(with: file) as? [String: Any])
        #expect(old.removeValue(forKey: "quickRecords") != nil)
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old)).quickHistory(at: at(4)).isEmpty)
    }
}
