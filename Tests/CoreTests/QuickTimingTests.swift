import Foundation
import Testing
@testable import DawnlineCore

@Suite struct QuickTimingTests {
    private let calendar = { var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return calendar }()
    /// 13:22 and some seconds.
    private func clock(_ seconds: Double) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 13, minute: 22))!.addingTimeInterval(seconds) }

    /// 30 minutes became 29 whenever it was past the half minute.
    @Test func goingBackAndForthChangesNothing() {
        for second in stride(from: 0.0, to: 60, by: 0.7) {
            for minutes in [1, 5, 30, 45, 600, 1440] {
                var timing = QuickTiming(now: clock(second))
                timing.set(minutes: minutes)
                timing.change(to: .time, now: clock(second), calendar: calendar)
                timing.change(to: .length, now: clock(second + 3), calendar: calendar)
                #expect(timing.minutes == minutes && timing.way == .length, "at second \(second)")
            }
        }
    }

    @Test func aTimeNeverComesSoonerThanTheMinutes() {
        var timing = QuickTiming(now: clock(40))
        timing.set(minutes: 1)
        timing.change(to: .time, now: clock(40), calendar: calendar)
        #expect(timing.time == clock(120), "13:24, and not 13:23 in twenty seconds")
        #expect(timing.end(at: clock(41), calendar: calendar) == clock(120))
        var even = QuickTiming(now: clock(0))
        even.set(minutes: 5)
        even.change(to: .time, now: clock(0), calendar: calendar)
        #expect(even.time == clock(300))
    }

    @Test func aPickedTimeBringsItsMinutes() {
        var timing = QuickTiming(now: clock(10))
        timing.change(to: .time, now: clock(10), calendar: calendar)
        timing.set(time: clock(3600))
        #expect(timing.length(at: clock(10), calendar: calendar) == 60)
        timing.change(to: .length, now: clock(10), calendar: calendar)
        #expect(timing.minutes == 60)
        // Earlier than now is tomorrow.
        timing.change(to: .time, now: clock(10), calendar: calendar)
        timing.set(time: clock(-120))
        #expect(timing.end(at: clock(10), calendar: calendar) == clock(86_400 - 120))
        timing.change(to: .length, now: clock(10), calendar: calendar)
        #expect(timing.minutes == 1438)
    }

    @Test func anUntouchedTaskGoesOnAsItIs() {
        let tea = QuickTask(name: "Tea", minutes: 5, now: clock(20))
        var timing = QuickTiming(tea, now: clock(100))
        #expect(timing.way == .time && timing.minutes == 4 && timing.start(at: clock(100)) == tea.start)
        for way in [QuickTiming.Way.length, .time, .length] {
            timing.change(to: way, now: clock(130), calendar: calendar)
            #expect(timing.end(at: clock(130), calendar: calendar) == tea.end && timing.length(at: clock(130), calendar: calendar) == 5)
        }
        #expect(timing.minutes == 4)
        // From now on it starts anew.
        timing.set(minutes: 10)
        #expect(timing.end(at: clock(130), calendar: calendar) == clock(730) && timing.start(at: clock(130)) == clock(130))
    }

    @Test func onlyWhatAQuickTaskCanTake() {
        var timing = QuickTiming(now: clock(0))
        #expect(timing.way == .length && timing.minutes == 10)
        timing.set(minutes: 0)
        #expect(timing.minutes == 1)
        timing.set(minutes: 99_999)
        #expect(timing.minutes == QuickTask.longest)
    }
}
