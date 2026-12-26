import Foundation
import Testing
@testable import DawnlineCore

@Suite struct SkyTests {
    private func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }
    private func at(_ zone: String, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar(zone).date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }
    private func sky(_ zone: String, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Sky {
        let now = at(zone, month, day, hour, minute)
        return Sky(at: now, place: Place(of: TimeZone(identifier: zone)!, at: now), calendar: calendar(zone))
    }

    /// Published times, in local time.
    @Test(arguments: [("Europe/Brussels", 12, 23, 8, 43, 16, 40), ("Europe/Brussels", 6, 21, 5, 29, 22, 0), ("America/New_York", 12, 23, 7, 18, 16, 32),
                      ("Australia/Sydney", 12, 23, 5, 43, 20, 6), ("Asia/Calcutta", 3, 21, 5, 42, 17, 48)])
    func sunriseAndSunsetAreRight(zone: String, month: Int, day: Int, riseHour: Int, riseMinute: Int, setHour: Int, setMinute: Int) throws {
        let noon = at(zone, month, day, 12)
        guard case .normal(let rise, let set) = SunDay(on: noon, at: Place(of: TimeZone(identifier: zone)!, at: noon), calendar: calendar(zone)) else {
            Issue.record("the sun has to rise there")
            return
        }
        #expect(abs(rise.timeIntervalSince(at(zone, month, day, riseHour, riseMinute))) < 6 * 60, "\(rise)")
        #expect(abs(set.timeIntervalSince(at(zone, month, day, setHour, setMinute))) < 6 * 60, "\(set)")
    }

    @Test func aWinterDayGoesThroughEveryPhase() {
        let hours = [3, 9, 10, 13, 17, 20].map { sky("Europe/Brussels", 12, 23, $0) }
        #expect(hours.map(\.phase) == [.night, .dawn, .morning, .day, .dusk, .night])
        #expect(hours.map(\.hasMoon) == [true, false, false, false, false, true])
        #expect(sky("Europe/Brussels", 6, 21, 21).phase != .night, "it is still light on a summer evening")
    }

    @Test func theSunCrossesFromLeftToRight() {
        let places = (9...16).map { sky("Europe/Brussels", 12, 23, $0) }
        #expect(places.map(\.place) == places.map(\.place).sorted())
        #expect(abs(sky("Europe/Brussels", 12, 23, 12, 41).place - 0.5) < 0.02)
        #expect(sky("Europe/Brussels", 12, 23, 13).height == 1)
        #expect(sky("Europe/Brussels", 12, 23, 8, 25).height < 0.1, "it comes from behind the horizon")
    }

    @Test func theMoonCrossesOverMidnight() {
        let before = sky("Europe/Brussels", 12, 23, 23, 59), after = sky("Europe/Brussels", 12, 24, 0, 1)
        #expect(before.hasMoon && after.hasMoon)
        #expect(after.place > before.place && after.place - before.place < 0.01)
    }

    @Test func farNorthTheSunCanStayUpOrDown() {
        #expect(sky("Arctic/Longyearbyen", 6, 21, 0).phase == .day)
        #expect(sky("Arctic/Longyearbyen", 12, 21, 12).phase == .night)
    }

    /// Every zone, around the clock, in all seasons: always on the screen, and never a jump other than from sun to moon.
    @Test func itNeverJumps() {
        for zone in TimeZone.knownTimeZoneIdentifiers.enumerated().filter({ $0.offset % 12 == 0 }).map(\.element) {
            for month in [3, 6, 9, 12] {
                var last: Sky?
                for minute in stride(from: 0, to: 24 * 60, by: 10) {
                    let now = sky(zone, month, 21, minute / 60, minute % 60)
                    #expect((0...1).contains(now.place) && (0...1).contains(now.height))
                    if let last, last.hasMoon == now.hasMoon { #expect(abs(now.place - last.place) < 0.12, "\(zone) \(month) \(minute)") }
                    last = now
                }
            }
        }
    }

    @Test func theMoonIsFullWhenItShouldBe() {
        // Full moon on 24 December 2026, new moon on 9 December.
        #expect(abs(Sky.moonAge(at: at("UTC", 12, 24, 1)) - 0.5) < 0.04)
        let new = Sky.moonAge(at: at("UTC", 12, 9, 1))
        #expect(min(new, 1 - new) < 0.04)
    }

    @Test func theMoonFillsFromTheOtherSideInTheSouth() {
        #expect(sky("Australia/Sydney", 12, 21, 1).isMoonMirrored)
        #expect(!sky("America/Toronto", 12, 21, 1).isMoonMirrored)
    }

    @Test func zonesWithoutACityStillWork() {
        #expect(sky("UTC", 3, 21, 12).phase == .day)
        #expect(sky("UTC", 3, 21, 0).phase == .night)
    }

    /// It gets dark when the sun sets, not when the clock says evening.
    /// Vancouver has kept summer time all year since 2026, and not every machine knows that, so its hours are right with either.
    @Test(arguments: [("Europe/Brussels", 12, 23, 8, 30, true), ("Europe/Brussels", 12, 23, 9, 0, false), ("Europe/Brussels", 12, 23, 16, 30, false), ("Europe/Brussels", 12, 23, 16, 50, true),
                      ("Europe/Brussels", 6, 21, 21, 30, false), ("Europe/Brussels", 6, 21, 22, 15, true), ("Europe/Brussels", 6, 21, 2, 0, true), ("Europe/Brussels", 6, 21, 7, 0, false),
                      ("America/Vancouver", 12, 26, 14, 0, false), ("America/Vancouver", 12, 26, 18, 0, true), ("Australia/Sydney", 12, 23, 19, 30, false), ("Australia/Sydney", 12, 23, 20, 30, true)])
    func itIsDarkWhenTheSunIsGone(zone: String, month: Int, day: Int, hour: Int, minute: Int, isDark: Bool) {
        #expect(Sky.isDark(at: at(zone, month, day, hour, minute), calendar: calendar(zone)) == isDark)
    }

    /// Far in the north there are days without a sunrise. They still have a morning.
    @Test func aDayWithoutTheSunIsNotAllDark() {
        #expect(!Sky.isDark(at: at("Arctic/Longyearbyen", 12, 26, 11), calendar: calendar("Arctic/Longyearbyen")))
        #expect(Sky.isDark(at: at("Arctic/Longyearbyen", 12, 26, 6), calendar: calendar("Arctic/Longyearbyen")))
    }
}
