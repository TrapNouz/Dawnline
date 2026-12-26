import Foundation

/// The surface of the ink that fills the screen while a task runs.
public struct InkSurface: Equatable, Sendable {
    /// From 0, empty, to 1, full.
    public var level: Double
    /// How high the waves are, in points on a screen of 440.
    public var swell: Double
    /// The time, which moves the waves along.
    public var seconds: Double

    public init(level: Double, swell: Double = 0, seconds: Double = 0) {
        self.level = level
        self.swell = swell
        self.seconds = seconds
    }

    /// Room below the screen for an empty one and above it for a full one, so that no wave shows then.
    static let room = 14.0

    /// The height of the surface, counted from the top.
    public func y(at x: Double, width: Double, height: Double) -> Double {
        let size = max(0.01, width / 440), place = x / size, room = Self.room * size, top = -room
        let wave = 0.62 * sin(place * 0.0165 + seconds * 2.3) + 0.38 * sin(place * 0.031 - seconds * 3.3)
        let still = height + room + (top - height - room) * min(1, max(0, level))
        return still + size * swell * wave
    }
}

/// Below the surface there are many fine lines. Each has a wave of its own. They lie close together at the top, and further apart the deeper they are.
extension InkSurface {
    public static let lines = 45

    /// The height of one of them, counted from the top. The first one is the surface itself.
    public func line(_ number: Int, at x: Double, width: Double, height: Double) -> Double {
        let size = max(0.01, width / 440), place = x / size, room = Self.room * size, deep = Double(number)
        let wave = 0.62 * sin(place * 0.0165 + seconds * 2.3 - deep * 0.16) + 0.38 * sin(place * 0.031 - seconds * 3.3 + deep * 0.22)
        let still = height + room - (height + 2 * room) * min(1, max(0, level))
        return still + size * (deep * 5 + deep * deep * 0.42 + (swell + 1.6 * deep) * wave)
    }

    /// How much of its colour a line has. All but the first stay behind the words.
    public static func strength(of number: Int) -> Double { number == 0 ? 1 : 0.2 + 0.5 * pow(1 - Double(number) / Double(lines - 1), 1.6) }
}

/// What the ink does in a routine. It rises while a task runs. Done fills the screen in one go, and the cooldown drains it again.
public struct InkMotion: Equatable, Sendable {
    public struct Pose: Equatable, Sendable {
        public var surface: InkSurface
        /// How much of the tick the pen has drawn, 0 to 1.
        public var tick = 0.0
        /// How much is seen of the words for what goes on now, and of the name of the task that was just done.
        public var words = 1.0, name = 0.0
        /// Everything on the page comes and goes with this.
        public var here = 1.0
        /// Right after the start: how much the button has turned into a line, and how far that has fallen. Nil once it has landed.
        public var fall: Fall?

        public struct Fall: Equatable, Sendable {
            public let flat: Double, drop: Double
        }
    }

    private enum Move: Equatable, Sendable { case starts, done, flows, ends(isDone: Bool) }

    /// Filling up, drawing the tick, showing it, and going over to what comes then, in seconds.
    static let fill = 0.7, tick = 0.42, show = 1.45, flow = 0.6
    /// When the line that was the button has fallen all the way down.
    static let land = 0.66
    /// How high the waves are while nothing special happens, and while it is paused.
    static let calm = 3.4, still = 1.2
    /// How long after something happened its last wave is gone.
    public static let length = 3.0

    public private(set) var run: RoutineRun?
    /// The task whose tick is being drawn.
    public private(set) var finished: RoutineTask?
    public private(set) var movedAt: Date?
    private var move = Move.flows
    /// Where the ink was when it last changed.
    private var from = 0.0

    public init(run: RoutineRun?) { self.run = run }

    /// It is over, and the page below comes back.
    public var isLeaving: Bool { if case .ends = move { true } else { false } }

    /// Where the ink belongs. A task fills it with its time, a cooldown drains it with its own.
    public static func level(of run: RoutineRun, at now: Date) -> Double {
        let length = run.endsAt.timeIntervalSince(run.startedAt), passed = (run.pausedAt ?? now).timeIntervalSince(run.startedAt)
        let part = length > 0 ? min(1, max(0, passed / length)) : 1
        return run.isResting ? 1 - part : part
    }

    public mutating func follow(_ new: RoutineRun?, isDone: Bool = false, at now: Date) {
        let before = pose(at: now).surface.level
        guard let old = isLeaving ? nil : run else {
            guard let new else { return }
            self = InkMotion(run: new)
            (move, movedAt) = (.starts, now)
            return
        }
        guard let new else {
            finished = isDone ? old.current : nil
            (move, movedAt, from) = (.ends(isDone: isDone), now, before)
            return
        }
        run = new
        // Someone finished what was going on. One whose time ran out on its own has filled the screen already.
        let ticked = new.finished.subtracting(old.finished)
        if !old.isResting, ticked.contains(old.current.id), new.index != old.index || new.isResting {
            finished = old.current
            (move, movedAt, from) = (.done, now, before)
        } else if abs(Self.level(of: new, at: now) - before) > 0.004 || new.isPaused != old.isPaused {
            // While the tick of the last one is still there, that goes on.
            guard !isTicking(at: now) else { return }
            (finished, move, movedAt, from) = (nil, .flows, now, before)
        }
    }

    /// Whatever was moving is over.
    public mutating func rest() {
        guard !isLeaving else { return run = nil }
        (finished, movedAt, move) = (nil, nil, .flows)
    }

    private func isTicking(at now: Date) -> Bool { move == .done && movedAt.map { now.timeIntervalSince($0) < Self.show + Self.flow } ?? false }

    /// `isStill` is for someone who wants no motion: no waves and no pen, only where the ink is.
    public func pose(at now: Date, isStill: Bool = false) -> Pose {
        let level = run.map { Self.level(of: $0, at: now) } ?? 0, isPaused = run?.isPaused ?? false
        // Always the same for the same moment, and never a large number.
        let seconds = isStill ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 20_000)
        var pose = Pose(surface: InkSurface(level: level, swell: isStill ? 0 : isPaused ? Self.still : Self.calm, seconds: seconds))
        if isStill {
            if isLeaving { pose.here = 0 }
            return pose
        }
        guard let movedAt else { return pose }
        let time = now.timeIntervalSince(movedAt)
        func splash(_ size: Double, _ calm: Double) -> Double { size * exp(-max(0, time) * calm) }
        switch move {
        case .starts:
            // The line lands, and that makes the first waves.
            pose.surface.swell = time < Self.land ? 0 : pose.surface.swell + 24 * exp(-(time - Self.land) * 2.4)
            pose.here = Self.ease(time / 0.24)
            pose.words = Self.ease((time - 0.42) / 0.45)
            if time < Self.land { pose.fall = Pose.Fall(flat: Self.ease((time - 0.02) / 0.32), drop: pow(min(1, max(0, (time - 0.36) / (Self.land - 0.36))), 2)) }
        case .flows:
            pose.surface.level = from + (level - from) * Self.ease(time / Self.flow)
            pose.surface.swell += splash(isPaused ? 5 : 12, 2.4)
        case .done:
            let filled = from + (1 - from) * Self.ease(time / Self.fill)
            pose.surface.level = filled + (level - filled) * Self.ease((time - Self.show) / Self.flow)
            pose.surface.swell += splash(30, 1.9)
            pose.tick = Self.ease((time - 0.38) / Self.tick)
            pose.name = 1 - Self.ease((time - Self.show + 0.2) / 0.2)
            pose.words = Self.ease((time - Self.show) / 0.4)
        case .ends(let isDone):
            pose.surface.swell += splash(isDone ? 30 : 12, 1.9)
            pose.surface.level = isDone ? from + (1 - from) * Self.ease(time / Self.fill) : from * (1 - Self.ease(time / 0.5))
            pose.tick = isDone ? Self.ease((time - 0.38) / Self.tick) : 0
            (pose.name, pose.words) = (isDone ? 1 : 0, 0)
            pose.here = 1 - Self.ease((time - (isDone ? Self.show : 0.1)) / 0.45)
        }
        return pose
    }

    /// When the page below may be used again.
    public var leavesAt: Date? {
        guard case .ends(let isDone) = move else { return nil }
        return movedAt?.addingTimeInterval(isDone ? Self.show + 0.45 : 0.55)
    }

    public static func ease(_ part: Double) -> Double {
        let x = min(1, max(0, part))
        return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }
}

/// The drop that spreads over the screen when someone chooses a theme.
public struct InkDrop: Sendable {
    public let spot: Spot
    let reach: Double

    public init(spot: Spot, width: Double, height: Double) {
        self.spot = spot
        reach = hypot(max(spot.x, width - spot.x), max(spot.y, height - spot.y)) + 24
    }

    /// Its edge at one moment, 0 to 1. It wobbles a little on its way, and at the end it is outside of the screen on every side.
    public func edge(at part: Double) -> [Spot] {
        let count = 120, soft = 9 * sin(.pi * part), size = max(0.5, reach * part)
        return (0..<count).map { step in
            let angle = Double(step) / Double(count) * 2 * .pi
            let radius = max(0.5, size + min(size * 0.2, soft) * (0.62 * sin(angle * 5 + part * 9) + 0.38 * sin(angle * 3 - part * 7)))
            return Spot(spot.x + radius * cos(angle), spot.y + radius * sin(angle))
        }
    }
}

/// The small picture of a theme, which goes round by itself: what runs in it at one moment of its round, 0 to 1.
public struct ThemeRound: Equatable, Sendable {
    /// How long one round takes, in seconds.
    public static let length = 4.7

    /// Original: how high the light is.
    public let light: Double
    /// Horizon: how far the sun is on its way, and how much of it is seen.
    public let sun: Double, sunlight: Double
    /// Ink: how full it is, how high its waves are, how much of the tick is there, and whether it is the tick that shows.
    public let ink: InkSurface, tick: Double, isFull: Bool
    /// The time on each of them, in seconds.
    public let left: (light: Double, ink: Double)

    public init(at part: Double) {
        let part = part - part.rounded(.down)
        func way(_ from: Double, _ to: Double) -> Double { min(1, max(0, (part - from) / (to - from))) }
        func wave(_ x: Double) -> Double { 0.5 - 0.5 * cos(.pi * x) }
        light = part < 0.7 ? wave(way(0.04, 0.7)) : part < 0.85 ? 1 : 1 - InkMotion.ease(way(0.85, 1))
        sun = wave(way(0.04, 0.8))
        sunlight = min(wave(way(0, 0.08)), 1 - wave(way(0.9, 1)))
        let spent = wave(way(0.04, 0.46)), drained = wave(way(0.66, 0.95))
        let level = part < 0.48 ? 0.7 * spent : part < 0.66 ? 0.7 + 0.3 * InkMotion.ease(way(0.48, 0.58)) : 1 - drained
        // The picture is small, so its waves are higher than they would be.
        ink = InkSurface(level: level, swell: 5 + (part < 0.48 ? 0 : 26 * exp(-(part - 0.48) * 12)), seconds: part * 4.6)
        tick = InkMotion.ease(way(0.54, 0.61))
        isFull = part >= 0.48 && part < 0.645
        left = (300 - 240 * light, part < 0.48 ? 300 - 204 * spent : 60 * (1 - drained))
    }

    public static func == (one: Self, other: Self) -> Bool { one.light == other.light && one.sun == other.sun && one.ink == other.ink && one.tick == other.tick }
}
