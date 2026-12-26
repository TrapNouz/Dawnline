import Foundation

extension Sky {
    /// Whether it is dark outside, so that a bright page would hurt the eyes. It goes by the sun: from half an hour before it sets until it rises.
    /// From five on it counts as dark in any case, because a room can be dark long before the sky is.
    public static func isDark(at now: Date, calendar: Calendar) -> Bool {
        if DayPart(at: now, calendar: calendar) == .evening { return true }
        switch SunDay(on: now, at: Place(of: calendar.timeZone, at: now), calendar: calendar) {
        case .normal(let rise, let set): return now < rise || now > set - 30 * 60
        case .alwaysUp: return false
        // Where the sun doesn't come up at all, people still have a day.
        case .alwaysDown: return calendar.component(.hour, from: now) < 8
        }
    }
}
