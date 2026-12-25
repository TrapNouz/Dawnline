import Foundation

/// The line between night and day, bent like the edge of the earth from high above.
public struct DawnArc: Equatable, Sendable {
    public let width: Double

    public init(width: Double) { self.width = width }

    public var radius: Double { width * 2.24 }

    /// `top` is its highest point, in the middle.
    public func y(at x: Double, top: Double) -> Double {
        let away = x - width / 2
        return top + radius - (radius * radius - away * away).squareRoot()
    }
}

/// Where things are on the page of a running routine, counted from the top of the screen.
public struct DawnFrame: Equatable, Sendable {
    public let width: Double, height: Double
    /// What the clock takes, and the tab bar.
    public let above: Double, below: Double

    public init(width: Double, height: Double, above: Double, below: Double) {
        self.width = width
        self.height = height
        self.above = above
        self.below = below
    }

    /// The line before the first task, above the buttons, and after the last one, below the ones at the top.
    public var low: Double { height - below - 128 }
    public var high: Double { above + 58 }
    /// How much of the way every task gets at least, so that there is room for its mark.
    public var least: Double { 38 / max(1, low - high) }

    /// The highest point of the line. Above 1, the light leaves the screen.
    public func y(_ light: Double) -> Double { light <= 1 ? low + (high - low) * light : high - (light - 1) * 4 * (high + 110) }
    public func sunX(_ progress: Double) -> Double { 34 + progress * (width - 68) }
    /// The marks of the tasks stand at the right edge, each just below the line once its task is over.
    public var markX: Double { width - 34 }
    public func markY(_ mark: Double) -> Double { y(mark) + 37 }
    public var arc: DawnArc { DawnArc(width: width) }
}

/// Takes the line and its sun to wherever they are sent, as if on a soft spring. The place may change on the way, even with every picture.
public final class DawnFollower {
    public struct Place: Equatable, Sendable {
        /// The highest point of the line.
        public var top: Double
        /// Where the sun is on it, 0 to 1.
        public var sun: Double

        public init(top: Double, sun: Double) {
            self.top = top
            self.sun = sun
        }
    }

    private var place: Place
    private var speed = Place(top: 0, sun: 0)
    private var last: Date?

    public init(at place: Place) { self.place = place }

    /// Where they are when the next picture is drawn. One that takes long holds them up, so nothing is skipped.
    public func picture(at now: Date, to goal: Place) -> Place {
        var left = last.map { min(DawnClock.step, max(0, now.timeIntervalSince($0))) } ?? 0
        last = max(last ?? now, now)
        // Small steps, so that it moves the same however often it is drawn.
        while left > 0 {
            let part = min(left, 1.0 / 240)
            left -= part
            func pull(_ here: inout Double, _ speed: inout Double, _ goal: Double) {
                speed += (34 * (goal - here) - 11.2 * speed) * part
                here += speed * part
            }
            pull(&place.top, &speed.top, goal.top)
            pull(&place.sun, &speed.sun, goal.sun)
        }
        return place
    }

    /// Close enough that nobody would see the rest of the way.
    public func hasArrived(at goal: Place) -> Bool { abs(place.top - goal.top) < 0.4 && abs(speed.top) < 2 && abs(place.sun - goal.sun) < 0.002 }

    public func rest(at goal: Place) {
        place = goal
        speed = Place(top: 0, sun: 0)
        last = nil
    }
}

/// Everything that moves on the page of a running routine. It is told what happened, and says how the page looks at any moment.
public struct DawnMotion: Equatable, Sendable {
    /// After this long, everything that was set off has come to rest.
    public static let length = 1.75
    /// When the land comes at the start and goes at the end, in seconds from there, and how long that takes.
    public static let landComes = (after: 0.45, over: 0.4), landGoes = (after: 0.28, over: 0.34)
    /// So far above the last task that nothing of the night is left on the screen.
    static let gone = 1.25

    public struct Sun: Equatable, Sendable {
        public var spot: Spot
        /// 0 is out of sight behind the line, and 1 is where it stays.
        public var up: Double
    }

    /// A sun on its way into the tick of a task that is done.
    public struct Flight: Equatable, Sendable {
        /// Nil at the end of the whole routine, where it lands in the badge of the next page.
        public let task: UUID?
        public var ball: SunLeap.Ball?
        public var marks: [Mark]
        public var hasLanded: Bool
        /// How large the tick is.
        public var tick: Double
    }

    public struct Pose: Equatable, Sendable {
        /// The highest point of the line.
        public var top: Double
        /// How much of the page is there, 0 to 1. The line comes before it and goes after it.
        public var here: Double
        /// How much of its words is there. At the end they go first, so that they never lie over those of the next page.
        public var words: Double
        public var sun: Sun?
        /// How strong the light behind the line is, and what is added to it for a moment.
        public var glow: Double
        public var flash: Double
        /// How close the next sun is, during a cooldown.
        public var promise: Double
        public var flights: [Flight]
        /// The rays a new sun stretches.
        public var rays: [Mark]
    }

    /// What is on the page.
    public private(set) var run: RoutineRun?
    /// It is over, and its light goes all the way up.
    public private(set) var isLeaving = false
    /// When something was last set off. Nil once all of it has come to rest.
    public private(set) var movedAt: Date?

    /// The light on its way from one height to the next.
    private struct Move: Equatable {
        enum Kind { case arrives, climbs, leaves }
        let kind: Kind
        let light: Double
        let here: Double
        let words: Double
        let since: Date
    }

    private struct Leap: Equatable {
        let task: UUID?
        let from: Spot
        let to: Spot
        let since: Date
    }

    /// A sun that goes down where it is, because its task was left without being done. Or one that glides from there to a new place.
    private struct Place: Equatable {
        let x: Double
        let since: Date
    }

    private struct Dim: Equatable {
        let glow: Double
        let since: Date
    }

    private var move: Move?
    private var leaps: [Leap] = []
    private var dip: Place?
    private var drift: Place?
    private var dim: Dim?
    private var risesAt = Date.distantPast
    private var flashedAt = Date.distantPast

    /// `run` is one that is already going. Nothing moves then.
    public init(run: RoutineRun?) { self.run = run }

    /// When the last sun that is in the air lands.
    public var landsAt: Date? { leaps.last.map { $0.since + SunLeap.landing } }

    // MARK: What happened

    /// The routine started, a task was done or left, the next one began, it was paused, or it is over. `isDone` tells whether the last task was done.
    public mutating func follow(_ new: RoutineRun?, isDone: Bool = false, in frame: DawnFrame, at now: Date) {
        let before = pose(at: now, in: frame)
        guard let old = isLeaving ? nil : run else {
            guard let new else { return }
            // From above the screen, or from where the last one is just leaving it.
            let light = light(at: now, in: frame).light
            self = DawnMotion(run: new)
            move = Move(kind: .arrives, light: light, here: before.here, words: 1, since: now)
            risesAt = now + 0.85
            (flashedAt, movedAt) = (now, now)
            return
        }
        let line = old.dawnLine(least: frame.least), start = light(at: now, in: frame), sun = isUp(at: now) ? before.sun : nil
        guard let new else {
            move = Move(kind: .leaves, light: start.light, here: start.here, words: start.words, since: now)
            if let sun {
                // The last one was done: its sun jumps up into the badge of the page that comes.
                if isDone { leaps.append(Leap(task: nil, from: sun.spot, to: Spot(frame.width / 2, frame.height * 0.23), since: now)) } else { dip = Place(x: sun.spot.x, since: now) }
            }
            isLeaving = true
            (flashedAt, movedAt) = (now, now)
            return
        }
        run = new
        if new.isPaused != old.isPaused {
            dim = Dim(glow: before.glow - 0.5 * before.flash, since: now)
            movedAt = now
        }
        let finished = new.finished.subtracting(old.finished), isNext = new.index != old.index || new.isResting != old.isResting
        for (index, task) in old.tasks.enumerated() where finished.contains(task.id) {
            let mark = Spot(frame.markX, frame.markY(line.marks[index]))
            if let sun, task.id == old.current.id {
                leaps.append(Leap(task: task.id, from: sun.spot, to: mark, since: now))
            } else {
                // Its sun is gone already, because its time ran out before. Then only the tick lights up.
                leaps.append(Leap(task: task.id, from: mark, to: mark, since: now - (SunLeap.landing - 0.02)))
            }
            (flashedAt, movedAt) = (now, now)
        }
        // A minute more changes how the way is shared out.
        guard isNext || abs(new.light(at: now, on: new.dawnLine(least: frame.least)) - start.light) > 0.002 else { return }
        if let sun, !isNext { drift = Place(x: sun.spot.x, since: now) }
        if let sun, isNext, finished.isEmpty { dip = Place(x: sun.spot.x, since: now) }
        if isNext { drift = nil }
        if new.index != old.index {
            // One after the other: the new sun waits until the last one has landed or set.
            risesAt = now + (sun == nil ? 0.05 : finished.isEmpty ? 0.42 : SunLeap.landing + 0.02)
        }
        move = Move(kind: .climbs, light: start.light, here: start.here, words: 1, since: now)
        movedAt = now
        if isNext { flashedAt = now }
    }

    /// Everything has come to rest. What was only there to move goes.
    public mutating func rest() { self = DawnMotion(run: isLeaving ? nil : run) }

    // MARK: How it looks

    /// `badge` is where the last sun lands, once the page it lands on is there. `isStill` leaves out what moves all the time.
    public func pose(at now: Date, in frame: DawnFrame, badge: Spot? = nil, isStill: Bool = false) -> Pose {
        let height = light(at: now, in: frame)
        // The light creeps for minutes. While nothing else moves, it goes from pixel to pixel, so that most of the page needs no new picture.
        func pixel(_ value: Double) -> Double { movedAt == nil ? (value * 3).rounded() / 3 : value }
        var pose = Pose(top: pixel(frame.y(height.light)), here: height.here, words: height.words, glow: glow(at: now), flash: 0, promise: 0, flights: [], rays: [])
        guard let run else { return pose }
        func sun(at x: Double, _ up: Double) -> Sun {
            // It lies on the line, a little less than half of it behind.
            Sun(spot: Spot(x, frame.arc.y(at: x, top: pose.top) - 5 + 34 * (1 - up)), up: up)
        }
        if let dip, now.timeIntervalSince(dip.since) < 0.4 {
            pose.sun = sun(at: dip.x, SunRise.setting(at: now.timeIntervalSince(dip.since)))
        } else if isUp(at: now) {
            let time = now.timeIntervalSince(risesAt), x = frame.sunX(run.progress(at: now))
            let up = sun(at: drift.map { mix($0.x, x, Self.settle(now.timeIntervalSince($0.since), over: 0.8)) } ?? pixel(x), SunRise.height(at: time))
            pose.sun = up
            pose.rays = SunRise.marks(at: time, around: up.spot)
        }
        let time = now.timeIntervalSince(flashedAt)
        pose.flash = time <= 0 || time >= 1.1 ? 0 : min(1, time / 0.06) * (1 - time / 1.1) * (1 - time / 1.1)
        if run.isResting, !isLeaving {
            // Before a sunrise the sky gets brighter where it will be. Until then the light breathes.
            let part = run.progress(at: now), passed = (run.pausedAt ?? now).timeIntervalSince(run.startedAt)
            pose.promise = part * part * height.here
            if !isStill { pose.flash = max(pose.flash, limit(passed) * (0.1 + 0.08 * sin(passed * 1.7))) }
        }
        pose.glow += 0.5 * pose.flash
        pose.flights = leaps.map { leap in
            let time = now.timeIntervalSince(leap.since), jump = SunLeap(from: leap.from, to: leap.task == nil ? badge ?? leap.to : leap.to, power: leap.task == nil ? 1.7 : 1)
            return Flight(task: leap.task, ball: leap.from == leap.to ? nil : jump.ball(at: time), marks: jump.marks(at: time), hasLanded: time >= SunLeap.landing, tick: jump.tick(at: time))
        }
        return pose
    }

    private func isUp(at now: Date) -> Bool { !isLeaving && run?.isResting == false && now > risesAt }

    /// 0 to 1, with a soft end. The light glides, it never jumps.
    static func settle(_ time: Double, over length: Double) -> Double {
        guard time > 0 else { return 0 }
        let speed = turn / length, calm = 0.93, sway = speed * (1 - calm * calm).squareRoot()
        return 1 - exp(-calm * speed * time) * (cos(sway * time) + calm * speed / sway * sin(sway * time))
    }

    private func light(at now: Date, in frame: DawnFrame) -> (light: Double, here: Double, words: Double) {
        guard let run else { return (Self.gone, 0, 0) }
        let goal = isLeaving ? Self.gone : run.light(at: now, on: run.dawnLine(least: frame.least))
        guard let move else { return (goal, isLeaving ? 0 : 1, isLeaving ? 0 : 1) }
        let time = now.timeIntervalSince(move.since)
        func height(_ length: Double) -> Double { mix(move.light, goal, Self.settle(time, over: length)) }
        switch move.kind {
        // The night falls over the page it was started from. Its own things come when most of that is covered.
        case .arrives: return (height(0.95), max(limit(move.here - time / 0.3), easeBoth((time - Self.landComes.after) / Self.landComes.over)), move.words)
        case .climbs: return (height(0.8), max(move.here, easeBoth(time / 0.3)), move.words)
        // The day goes over all of it first. Then the next page shows.
        case .leaves: return (height(1.2), move.here * (1 - easeBoth((time - Self.landGoes.after) / Self.landGoes.over)), move.words * (1 - easeBoth((time - 0.05) / 0.28)))
        }
    }

    /// While it is paused, the light is low.
    private func glow(at now: Date) -> Double {
        let goal = run?.isPaused == true ? 0.45 : 0.72
        return dim.map { mix($0.glow, goal, easeBoth(now.timeIntervalSince($0.since) / 0.5)) } ?? goal
    }
}

/// The time for everything that moves on the page. When one picture takes long, it waits for it, instead of skipping what should have been seen.
public final class DawnClock {
    /// The most that may pass from one picture to the next.
    public static let step = 0.05
    /// How far it is behind the real time.
    public private(set) var lag = 0.0
    private var last: Date?

    public init() {}

    /// The same moment on this clock.
    public func time(_ real: Date) -> Date { real.addingTimeInterval(-lag) }

    /// Something is set off. Nothing has been seen of it yet, so the first picture shows its beginning, however late it comes.
    public func start(at real: Date) -> Date {
        if last == nil { last = real }
        return time(real)
    }

    /// A picture is about to be drawn.
    public func picture(at real: Date) -> Date {
        if let last {
            lag += max(0, real.timeIntervalSince(last) - Self.step)
            self.last = max(last, real)
        }
        return time(real)
    }

    /// Nothing moves any more, so it shows the real time again.
    public func rest() {
        lag = 0
        last = nil
    }
}
