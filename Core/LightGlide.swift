import Foundation

/// The light on the line of a day's routines, on its way from one to another. It leaves a wave behind that calms down once it is there.
/// Places are counted in routines: 0 is the first one, 1.5 is halfway between the second and the third.
public struct LightGlide: Equatable, Sendable {
    /// How long the light is on its way, and how long the wave goes on after that.
    public static let way: TimeInterval = 0.62, calm: TimeInterval = 0.5
    public static let time = way + calm

    public let from: Double
    public let to: Double
    public let start: Date

    public init(from: Double, to: Double, start: Date) {
        self.from = from
        self.to = to
        self.start = start
    }

    /// Where the light is, how strong its wave is, and to which side it goes.
    public struct Pose: Equatable, Sendable {
        public var place: Double
        /// 0 is a calm line, 1 the strongest wave.
        public var wave: Double
        /// 1 to the right, -1 to the left.
        public var side: Double
        /// Moves the wave along.
        public var phase: Double

        public static func resting(at place: Double) -> Pose { Pose(place: place, wave: 0, side: 1, phase: 0) }

        /// While a finger holds it.
        public static func held(at place: Double, side: Double, phase: Double) -> Pose { Pose(place: place, wave: 0.45, side: side, phase: phase) }

        /// How far the line is off its place, from -1 to 1, so many points behind the light. Nothing moves in front of it.
        public func ripple(behind distance: Double) -> Double {
            guard wave > 0, distance > 0 else { return 0 }
            return wave * min(1, distance / 26) * exp(-distance / 74) * sin(distance / 7.5 + phase)
        }
    }

    public func isOver(at now: Date) -> Bool { now.timeIntervalSince(start) >= Self.time }

    public func pose(at now: Date) -> Pose {
        // A clock that was set back must not hold it.
        let gone = max(0, now.timeIntervalSince(start)), part = min(1, gone / Self.way)
        guard gone < Self.time, from != to else { return .resting(at: to) }
        // Slow, fast, slow, and a little over its goal.
        let eased = part * part * part * (part * (part * 6 - 15) + 10), over = sin(.pi * part) * part * part * 0.05
        let up = min(1, part / 0.35), down = gone > Self.way ? 1 - (gone - Self.way) / Self.calm : 1
        return Pose(place: from + (to - from) * (eased + over), wave: up * down * down, side: to > from ? 1 : -1, phase: -gone * 13)
    }
}
