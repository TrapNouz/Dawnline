import Foundation

/// Roughly where the phone is. The city of its time zone is close enough for the sun, and needs no permission.
public struct Place: Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public init(of zone: TimeZone, at date: Date) {
        if let known = Self.known[zone.identifier] {
            self = known
        } else {
            // A zone without a city: the right part of the world, at the equator.
            self.init(latitude: 0, longitude: Double(zone.secondsFromGMT(for: date)) / 240)
        }
    }

    private static let known: [String: Place] = {
        var places: [String: Place] = [:]
        for row in ZonePlaces.table.split(separator: "\n") {
            let parts = row.split(separator: " ")
            guard parts.count == 3, let latitude = Double(parts[1]), let longitude = Double(parts[2]) else { continue }
            places[String(parts[0])] = Place(latitude: latitude, longitude: longitude)
        }
        return places
    }()
}

/// When the sun comes up and goes down on one day.
public enum SunDay: Equatable, Sendable {
    case normal(rise: Date, set: Date)
    case alwaysUp
    case alwaysDown

    /// The sunrise equation, right to within a few minutes.
    public init(on date: Date, at place: Place, calendar: Calendar) {
        let radians = Double.pi / 180
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
        let days = (noon.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545 + place.longitude / 360).rounded()
        let mean = days + 0.0009 - place.longitude / 360
        let anomaly = (357.5291 + 0.98560028 * mean).truncatingRemainder(dividingBy: 360)
        let centre = 1.9148 * sin(anomaly * radians) + 0.02 * sin(2 * anomaly * radians) + 0.0003 * sin(3 * anomaly * radians)
        let longitude = (anomaly + centre + 180 + 102.9372).truncatingRemainder(dividingBy: 360)
        let transit = 2451545 + mean + 0.0053 * sin(anomaly * radians) - 0.0069 * sin(2 * longitude * radians)
        let tilt = asin(sin(longitude * radians) * sin(23.44 * radians))
        let part = (sin(-0.833 * radians) - sin(place.latitude * radians) * sin(tilt)) / (cos(place.latitude * radians) * cos(tilt))
        if part < -1 { self = .alwaysUp; return }
        if part > 1 { self = .alwaysDown; return }
        let half = acos(part) / radians / 360
        func moment(_ julian: Double) -> Date { Date(timeIntervalSince1970: (julian - 2440587.5) * 86400) }
        self = .normal(rise: moment(transit - half), set: moment(transit + half))
    }
}

/// What the sky looks like at one moment.
public struct Sky: Equatable, Sendable {
    public enum Phase: CaseIterable, Sendable { case night, dawn, morning, day, dusk }

    public var phase: Phase
    public var hasMoon: Bool
    /// How far the sun or the moon is on its way across, 0 to 1.
    public var place: Double
    /// 0 is behind the horizon, 1 is clear of it.
    public var height: Double
    /// 0 is a new moon, 0.5 a full one.
    public var moonAge: Double
    /// Seen from the southern half of the world, the moon fills from the other side.
    public var isMoonMirrored: Bool

    /// The sun is seen a little before it rises and after it sets.
    private static let glow: TimeInterval = 20 * 60, twilight: TimeInterval = 45 * 60

    public init(at now: Date, place: Place, calendar: Calendar) {
        moonAge = Self.moonAge(at: now)
        isMoonMirrored = place.latitude < 0
        func sun(_ offset: Int) -> SunDay { SunDay(on: calendar.date(byAdding: .day, value: offset, to: now) ?? now, at: place, calendar: calendar) }
        // The sun can set after midnight, so the days around this one count too.
        let days = [sun(-1), sun(0), sun(1)]
        guard case .normal = days[1] else {
            let hour = now.timeIntervalSince(calendar.startOfDay(for: now)) / 86400
            hasMoon = days[1] == .alwaysDown
            phase = hasMoon ? .night : .day
            self.place = min(1, max(0, hour))
            height = 1
            return
        }
        var up: [(rise: Date, set: Date)] = []
        for case .normal(let rise, let set) in days { up.append((rise, set)) }

        if let day = up.first(where: { now >= $0.rise - Self.glow && now <= $0.set + Self.glow }) {
            hasMoon = false
            self.place = Self.part(now, from: day.rise - Self.glow, to: day.set + Self.glow)
        } else {
            hasMoon = true
            let set = up.map(\.set).filter { $0 < now }.max() ?? now - 6 * 3600
            let rise = up.map(\.rise).filter { $0 > now }.min() ?? now + 6 * 3600
            self.place = Self.part(now, from: set + Self.glow, to: rise - Self.glow)
        }
        height = min(1, max(0, 3 * sin(.pi * self.place)))

        if up.contains(where: { abs(now.timeIntervalSince($0.rise)) <= Self.twilight }) {
            phase = .dawn
        } else if up.contains(where: { abs(now.timeIntervalSince($0.set)) <= Self.twilight }) {
            phase = .dusk
        } else if let day = up.first(where: { now > $0.rise && now < $0.set }) {
            phase = Self.part(now, from: day.rise, to: day.set) < 0.3 ? .morning : .day
        } else {
            phase = .night
        }
    }

    private static func part(_ now: Date, from start: Date, to end: Date) -> Double {
        min(1, max(0, now.timeIntervalSince(start) / max(1, end.timeIntervalSince(start))))
    }

    static func moonAge(at date: Date) -> Double {
        // Counted from the new moon of 6 January 2000, 18:14 UTC.
        let months = (date.timeIntervalSince1970 - 947_182_440) / (29.530588 * 86400)
        return months - months.rounded(.down)
    }
}
