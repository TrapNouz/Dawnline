import Foundation

/// What the sun does when a task is done: it jumps off the line and lands as the task's tick.
public struct SunLeap: Equatable, Sendable {
    /// Seconds from the tap until it lands, and until all of it is over.
    public static let landing = 0.72, length = 1.32
    /// How large the sun is on the line.
    public static let size = 24.0

    /// A round thing somewhere.
    public struct Ball: Equatable, Sendable {
        public var spot: Spot
        public var radius: Double
    }

    public let from: Spot
    public let to: Spot
    /// 1 for a task. More for the end of the whole routine.
    public let power: Double

    public init(from: Spot, to: Spot, power: Double = 1) {
        self.from = from
        self.to = to
        self.power = power
    }

    /// How much of the way it has gone. It takes a breath, shoots up, hangs there for a moment and drops.
    private func way(at time: Double) -> Double {
        let part = limit((time - 0.12) / (Self.landing - 0.12))
        return part < 0.5 ? 0.5 * (1 - pow(1 - 2 * part, 1.7)) : 0.5 + 0.5 * pow(2 * part - 1, 1.7)
    }

    private func spot(_ way: Double) -> Spot {
        let rest = 1 - way, over = Spot(from.x + (to.x - from.x) * 0.42, min(from.y, to.y) - 190)
        return Spot(rest * rest * from.x + 2 * rest * way * over.x + way * way * to.x, rest * rest * from.y + 2 * rest * way * over.y + way * way * to.y)
    }

    private func radius(_ way: Double) -> Double { Self.size * (1 - 0.62 * way * way) }

    /// The sun on its way, `time` seconds after the tap. Nil once it has landed.
    public func ball(at time: Double) -> Ball? {
        guard time < Self.landing else { return nil }
        let way = way(at: time), breath = 1 + 0.3 * sin(.pi * limit(time / 0.26))
        return Ball(spot: spot(way), radius: radius(way) * breath)
    }

    /// Its tail, and the burst when it lands.
    public func marks(at time: Double) -> [Mark] {
        guard time >= 0, time < Self.length else { return [] }
        var marks: [Mark] = []
        if time < Self.landing + 0.2 {
            // So close together that even at its fastest they are one tail and not a string of beads.
            for step in 1...Self.tail {
                let part = Double(step) / Double(Self.tail + 1), way = way(at: time - part * 0.22)
                guard way > 0, way < 1 else { continue }
                let spot = spot(way), size = radius(way) * (1 - part)
                marks.append(.light(Self.warm, at: spot, radius: size * 1.8, opacity: 0.12 * (1 - part), adds: false))
                marks.append(.disc(Self.pale, at: spot, radius: size * 0.62, opacity: 0.077 * (1 - part)))
            }
        }
        if let ball = ball(at: time) { marks.append(.light(Self.warm, at: ball.spot, radius: ball.radius * 3.4, opacity: 0.8, adds: false)) }
        let part = (time - Self.landing) / (Self.length - Self.landing)
        if part >= 0 {
            let out = easeOut(part), left = 1 - part, ring = (14 + 17 * out) * power
            marks.append(.light(Self.warm, at: to, radius: 74 * power, opacity: 0.95 * left * left, adds: false))
            marks.append(.ring(Self.orange, at: to, across: ring, up: ring, width: 4 * left + 0.5, opacity: pow(left, 1.3)))
            marks += Self.rays(around: to, from: (19 + 15 * out) * power, to: (27 + 23 * out - 10 * part) * power, turned: 0, width: 3.4 * (1 - 0.5 * part), opacity: pow(left, 0.9), Self.orange)
        }
        return marks
    }

    /// How large the tick is. It hops when the sun lands in it.
    public func tick(at time: Double) -> Double {
        let after = time - Self.landing
        return after <= 0 || time > Self.length + 0.6 ? 1 : 1 + 0.42 * exp(-6.2 * after) * cos(17 * after)
    }

    static let tail = 64
    static let orange = RGB(0xFF9A45), warm = RGB(0xFFB45E), pale = RGB(0xFFF1CF), beam = RGB(0xFFD08A)

    /// Nine of them, like the points of a badge.
    static func rays(around spot: Spot, from inner: Double, to outer: Double, turned: Double, width: Double, opacity: Double, _ colour: RGB) -> [Mark] {
        guard outer > inner, opacity > 0 else { return [] }
        return (0..<9).map { index in
            let angle = Double(index) / 9 * turn - .pi / 2 + turned
            return .line(colour, from: Spot(spot.x + cos(angle) * inner, spot.y + sin(angle) * inner), to: Spot(spot.x + cos(angle) * outer, spot.y + sin(angle) * outer), width: width, opacity: opacity)
        }
    }
}

/// How a new sun comes up when a task starts, and goes down when one is left without being done.
public enum SunRise {
    public static let length = 1.0

    /// 0 is out of sight and 1 is where it stays. It comes up a little too far and settles.
    public static func height(at time: Double) -> Double { time <= 0 ? 0 : time > 2 ? 1 : 1 - exp(-6.4 * time) * cos(9.4 * time) }

    /// It stretches its rays once.
    public static func marks(at time: Double, around spot: Spot, scale: Double = 1) -> [Mark] {
        let part = (time - 0.12) / 0.8
        guard part > 0, part < 1 else { return [] }
        return SunLeap.rays(around: spot, from: (29 + 5 * part) * scale, to: (31 + 17 * sin(.pi * pow(part, 0.8))) * scale, turned: 0.35 * part, width: 3 * scale, opacity: sin(.pi * pow(part, 0.7)), SunLeap.beam)
    }

    /// The other way: a soft dip behind the line.
    public static func setting(at time: Double) -> Double { 1 - easeBoth(time / 0.4) }
}
