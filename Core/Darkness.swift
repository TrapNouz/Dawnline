import Foundation

extension Sky {
    /// Whether the sun is down, right to within a few minutes.
    public static func isDark(at now: Date, calendar: Calendar) -> Bool {
        let place = Place(of: calendar.timeZone, at: now)
        // The sun can set after midnight, so the day before counts too.
        for offset in [0, -1] {
            switch SunDay(on: calendar.date(byAdding: .day, value: offset, to: now) ?? now, at: place, calendar: calendar) {
            case .normal(let rise, let set): if now >= rise, now < set { return false }
            case .alwaysUp: return false
            // Where the sun doesn't come up at all, people still have a day.
            case .alwaysDown: if offset == 0 { return !(8..<17).contains(calendar.component(.hour, from: now)) }
            }
        }
        return true
    }
}
