import Foundation
import Testing
@testable import DawnlineCore

private let start = Date(timeIntervalSince1970: 1_798_527_600)
private let frame = DawnFrame(width: 402, height: 874, above: 62, below: 96)

private func far(_ a: Spot, _ b: Spot) -> Double { ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot() }

/// Plays a routine picture by picture, the way the page does, and looks for anything that jumps.
private struct Film {
    var run: RoutineRun?
    var motion = DawnMotion(run: nil)
    var now = start
    var last: DawnMotion.Pose
    /// The largest step from one picture to the next.
    var line = 0.0, here = 0.0, glow = 0.0, sun = 0.0, ball = 0.0
    var problems: [String] = []
    private(set) var landed: Set<UUID> = []

    init(tasks: [RoutineTask], cooldown: Int = 0) {
        run = RoutineRun(tasks: tasks, cooldown: cooldown, now: start)
        last = motion.pose(at: start, in: frame)
    }

    /// Something happens, and the page hears of it in the same moment.
    mutating func happens(_ change: (inout RoutineRun?, Date) -> Void) {
        change(&run, now)
        let going = run.flatMap { $0.isOver ? nil : $0 }
        motion.follow(going, isDone: run.map { $0.isOver && $0.finished.contains($0.current.id) } ?? false, in: frame, at: now)
        look("right after it")
    }

    mutating func plays(_ seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) {
            now += 1.0 / 60
            if run?.catchUp(to: now) == true { happens { _, _ in } }
            if let moved = motion.movedAt, now.timeIntervalSince(moved) > DawnMotion.length { motion.rest() }
            look("in between")
        }
    }

    private mutating func look(_ message: String) {
        let pose = motion.pose(at: now, in: frame)
        line = max(line, abs(pose.top - last.top))
        // Off the screen nobody sees it.
        here = max(here, abs(pose.here - last.here))
        glow = max(glow, abs(pose.glow - last.glow))
        if let new = pose.sun, let old = last.sun { sun = max(sun, far(new.spot, old.spot)) }
        // One that comes or goes does so out of sight, or in the air.
        if last.sun == nil, let new = pose.sun, new.up > 0.2 { problems.append("a sun was suddenly there, \(message)") }
        if let old = last.sun, pose.sun == nil, old.up > 0.12 {
            let jumping = pose.flights.compactMap(\.ball).map { far($0.spot, old.spot) }.min() ?? 999
            if jumping > 12 { problems.append("a sun was suddenly gone, \(message)") }
        }
        for flight in pose.flights {
            if let new = flight.ball, let old = last.flights.first(where: { $0.task == flight.task })?.ball { ball = max(ball, far(new.spot, old.spot)) }
            if flight.hasLanded, let task = flight.task { landed.insert(task) }
        }
        last = pose
    }
}

private func tasks(_ minutes: [Int]) -> [RoutineTask] { minutes.enumerated().map { RoutineTask(name: "\($0.offset)", symbol: "star", minutes: $0.element) } }

@Suite struct DawnMotionTests {
    /// Everything that can happen, one after the other.
    @Test func nothingJumps() throws {
        let tasks = tasks([2, 5, 1, 12, 3])
        var film = Film(tasks: tasks, cooldown: 20)
        film.happens { _, _ in }
        film.plays(20)
        #expect(film.last.here == 1 && film.last.sun?.up == 1)
        film.happens { $0?.markDone(tasks[0].id, at: $1) }
        #expect(film.last.sun == nil && film.last.flights.first?.ball != nil, "the sun is in the air")
        film.plays(25)
        #expect(film.landed == [tasks[0].id])
        #expect(film.run?.index == 1 && film.last.sun?.up == 1, "after the cooldown a new one is up")
        film.plays(120)
        film.happens { $0?.addMinute(to: tasks[1].id, at: $1) }
        film.plays(4)
        film.happens { $0?.pause(at: $1) }
        film.plays(3)
        #expect(film.last.glow < 0.5)
        film.happens { $0?.resume(at: $1) }
        film.plays(3)
        film.happens { $0?.startNext(after: tasks[1].id, at: $1) }
        film.plays(66)
        #expect(film.run?.isResting == true && film.run?.timeUp == tasks[2].id, "its time ran out")
        film.happens { $0?.markDone(tasks[2].id, at: $1) }
        film.plays(20)
        #expect(film.landed == [tasks[0].id, tasks[2].id])
        film.happens { $0?.markDone(tasks[3].id, at: $1) }
        film.plays(1)
        film.happens { $0?.startNext(after: tasks[3].id, at: $1) }
        film.plays(5)
        film.happens { $0?.markDone(tasks[4].id, at: $1) }
        #expect(film.run?.isOver == true && film.motion.isLeaving)
        film.plays(3)
        #expect(film.motion.run == nil && film.last.top < -60 && film.last.here == 0 && film.last.flights.isEmpty)
        #expect(film.problems.isEmpty, "\(film.problems)")
        // The page is 874 high. Quick is fine, a jump is not.
        #expect(film.line < 52, "\(film.line)")
        #expect(film.here < 0.09, "\(film.here)")
        #expect(film.glow < 0.2, "\(film.glow)")
        #expect(film.sun < 9, "\(film.sun)")
        #expect(film.ball < 40, "\(film.ball)")
    }

    /// Several taps within a second: every sun still gets where it was going.
    @Test func quickTapsKeepEverySun() {
        let tasks = tasks([3, 3, 3, 3])
        var film = Film(tasks: tasks)
        film.happens { _, _ in }
        film.plays(2)
        film.happens { $0?.markDone(tasks[0].id, at: $1) }
        film.plays(0.3)
        film.happens { $0?.markDone(tasks[1].id, at: $1) }
        #expect(film.last.flights.count == 2 && film.last.flights[0].ball != nil, "the first one is still in the air")
        film.plays(0.9)
        film.happens { $0?.startNext(after: tasks[2].id, at: $1) }
        film.plays(0.1)
        film.happens { $0?.markDone(tasks[3].id, at: $1) }
        film.plays(0.4)
        film.happens { run, now in run = RoutineRun(tasks: tasks, now: now) }
        film.plays(3)
        #expect(film.landed == [tasks[0].id, tasks[1].id])
        #expect(film.problems.isEmpty, "\(film.problems)")
        #expect(film.line < 90 && film.here < 0.12, "\(film.line) \(film.here)")
        #expect(film.last.here == 1 && film.last.sun?.up == 1 && !film.motion.isLeaving)
    }

    @Test func theSunLandsInItsOwnTick() throws {
        let tasks = tasks([4, 6, 2])
        var run = try #require(RoutineRun(tasks: tasks, now: start)), motion = DawnMotion(run: run)
        #expect(motion.movedAt == nil, "one that was going already does not start again")
        let now = start + 100, before = try #require(motion.pose(at: now, in: frame).sun), mark = Spot(frame.markX, frame.markY(run.dawnLine(least: frame.least).marks[0]))
        run.markDone(tasks[0].id, at: now)
        motion.follow(run, in: frame, at: now)
        let first = try #require(motion.pose(at: now, in: frame).flights.first)
        #expect(first.task == tasks[0].id && !first.hasLanded)
        #expect(first.ball?.spot == before.spot)
        let lands = try #require(motion.landsAt), close = motion.pose(at: lands - 0.001, in: frame).flights[0], there = motion.pose(at: lands + 0.001, in: frame).flights[0]
        #expect(far(try #require(close.ball).spot, mark) < 2 && !close.hasLanded)
        #expect(there.ball == nil && there.hasLanded && !there.marks.isEmpty)
        // The line has passed the mark by then, so its tick lies in the day.
        #expect(frame.arc.y(at: frame.markX, top: motion.pose(at: lands, in: frame).top) < mark.y - 8)
        // And only then does the next sun come up.
        #expect(motion.pose(at: lands, in: frame).sun == nil)
        #expect(motion.pose(at: lands + 0.3, in: frame).sun != nil)
        #expect(motion.pose(at: lands + 0.3, in: frame).rays.count == 9)
    }

    /// At the end it lands in the badge of the next page, wherever that is.
    @Test func theLastSunLandsInTheBadge() throws {
        let tasks = tasks([4])
        var run = try #require(RoutineRun(tasks: tasks, now: start)), motion = DawnMotion(run: run)
        run.markDone(tasks[0].id, at: start + 60)
        #expect(run.isOver)
        motion.follow(nil, isDone: true, in: frame, at: start + 60)
        let badge = Spot(201, 300), ball = try #require(motion.pose(at: start + 60 + SunLeap.landing - 0.001, in: frame, badge: badge).flights[0].ball)
        #expect(far(ball.spot, badge) < 2)
        // Ended early, or out of time, it only sets.
        for time in [60.0, 240] {
            var ended = DawnMotion(run: try #require(RoutineRun(tasks: tasks, now: start)))
            ended.follow(nil, in: frame, at: start + time)
            #expect(ended.pose(at: start + time + 0.1, in: frame).flights.isEmpty)
            #expect(ended.pose(at: start + time + 0.1, in: frame).sun != nil && ended.pose(at: start + time + 0.5, in: frame).sun == nil)
        }
    }

    /// Two pages of words on top of each other can't be read. The old ones are gone before the next page shows.
    @Test func oldWordsGoFirst() throws {
        var motion = DawnMotion(run: nil), run = RoutineRun(tasks: tasks([4]), now: start)
        motion.follow(run, in: frame, at: start)
        for step in 0...120 {
            let time = Double(step) / 60, pose = motion.pose(at: start + time, in: frame)
            #expect(pose.words == 1, "they come with the night")
            // The page below has until then to clear away its own.
            if time < 0.45 { #expect(pose.here == 0) }
        }
        motion.rest()
        #expect(motion.pose(at: start + 5, in: frame).words == 1)
        run?.markDone(tasks([4])[0].id, at: start + 60)
        motion.follow(nil, isDone: true, in: frame, at: start + 60)
        var last = 1.0
        for step in 0...120 {
            let pose = motion.pose(at: start + 60 + Double(step) / 60, in: frame)
            #expect(pose.words <= last && last - pose.words < 0.12)
            if pose.words > 0.15 { #expect(pose.here > 0.93, "nothing shows through yet") }
            last = pose.words
        }
        #expect(last == 0)
    }

    /// The marks at the side never cover each other or the buttons, on small phones either.
    @Test func thereIsRoomForTheMarks() {
        for frame in [frame, DawnFrame(width: 375, height: 667, above: 20, below: 62), DawnFrame(width: 440, height: 956, above: 62, below: 96)] {
            for lengths in [[2.0], [60, 1, 1, 30, 2], [1, 1, 1, 1, 1, 1, 1, 60]] {
                let marks = DawnLine(lengths: lengths, least: frame.least).marks.map(frame.markY)
                #expect(marks.allSatisfy { $0 > frame.above + 58 + 17 && $0 < frame.low + 37 })
                #expect(zip(marks, marks.dropFirst()).allSatisfy { $0 - $1 > 37 })
            }
        }
    }

    /// The first picture takes half a second, and one in the middle more than a second. All of it is still seen, only later.
    @Test func aSlowPictureSkipsNothing() throws {
        let run = try #require(RoutineRun(tasks: tasks([1, 2]), now: start)), clock = DawnClock()
        var motion = DawnMotion(run: nil), real = start, tops: [Double] = []
        motion.follow(run, in: frame, at: clock.start(at: real))
        for step in 0..<110 {
            real += step == 0 ? 0.5 : step == 20 ? 1.2 : 1.0 / 60
            tops.append(motion.pose(at: clock.picture(at: real), in: frame).top)
        }
        #expect(tops[0] < 100, "the night is still at the top: \(tops[0])")
        #expect(zip(tops, tops.dropFirst()).allSatisfy { abs($0 - $1) < 130 }, "it never leaves out a large piece")
        #expect(abs(clock.lag - 0.45 - 1.15) < 0.001)
        #expect(clock.time(real) == real - clock.lag)
        clock.rest()
        #expect(clock.lag == 0 && clock.picture(at: real + 9) == real + 9, "at rest it is the real time")
        // Quick pictures make no difference, and one that is asked for twice does not either.
        let quick = DawnClock(), begin = quick.start(at: start)
        #expect(begin == start)
        for step in 1...60 { for _ in 0..<2 { #expect(quick.picture(at: start + Double(step) / 60) == start + Double(step) / 60) } }
    }

    /// In the introduction the line goes from page to page. While a page slides in, its place changes with every picture.
    @Test func theLineFollowsAPageThatMoves() {
        func plays(_ rate: Double, _ goal: (Double) -> DawnFollower.Place) -> [DawnFollower.Place] {
            let follower = DawnFollower(at: DawnFollower.Place(top: 700, sun: 0.1))
            return (0...Int(2.2 * rate)).map { follower.picture(at: start + Double($0) / rate, to: goal(Double($0) / rate)) }
        }
        let high = DawnFollower.Place(top: 300, sun: 0.9)
        // Sent there at once, or led there step by step.
        for led in [false, true] {
            let all = plays(60) { time in led ? DawnFollower.Place(top: 700 - 400 * min(1, time / 0.6), sun: 0.9) : high }
            #expect(all[0].top == 700)
            #expect(abs(all.last!.top - 300) < 0.4 && abs(all.last!.sun - 0.9) < 0.002)
            let steps = zip(all, all.dropFirst()).map { $0.top - $1.top }
            #expect(steps.allSatisfy { $0 > -0.3 && $0 < 24 }, "it only climbs, and never jumps")
            #expect(zip(steps, steps.dropFirst()).allSatisfy { abs($0 - $1) < 4 }, "and it never stops on the way")
            #expect(all[45].top < 420, "it is not far behind: \(all[45].top)")
        }
        // The same at 120 pictures a second as at 30.
        let slow = plays(30) { _ in high }, quick = plays(120) { _ in high }
        for step in 0..<slow.count { #expect(abs(slow[step].top - quick[step * 4].top) < 1.5) }
    }

    /// A picture that takes a second holds it up, and it is still seen going all the way.
    @Test func theLineWaitsForASlowPicture() {
        let goal = DawnFollower.Place(top: 300, sun: 0.5), follower = DawnFollower(at: DawnFollower.Place(top: 700, sun: 0.5))
        _ = follower.picture(at: start, to: goal)
        #expect(follower.picture(at: start + 1, to: goal).top > 680)
        #expect(!follower.hasArrived(at: goal))
        for step in 1...150 { _ = follower.picture(at: start + 1 + Double(step) / 60, to: goal) }
        #expect(follower.hasArrived(at: goal))
        follower.rest(at: goal)
        #expect(follower.picture(at: start + 60, to: goal) == goal)
    }

    /// Most of the time nothing happens for minutes. Then the page has to be drawn again only now and then, or it would eat the battery.
    @Test func mostPicturesAreTheSame() throws {
        let motion = DawnMotion(run: try #require(RoutineRun(tasks: tasks([10, 20]), now: start)))
        var last = motion.pose(at: start + 100, in: frame), lines = 0, suns = 0
        for step in 1...(60 * 15) {
            let pose = motion.pose(at: start + 100 + Double(step) / 15, in: frame)
            if pose.top != last.top { lines += 1 }
            if pose.sun != last.sun { suns += 1 }
            #expect(pose.glow == last.glow && pose.flash == 0 && pose.rays.isEmpty && pose.flights.isEmpty)
            last = pose
        }
        #expect(lines > 20 && lines < 70, "in a minute: \(lines)")
        #expect(suns > 60 && suns < 260, "in a minute: \(suns)")
    }

    @Test func theLightGlides() {
        var last = 0.0
        for step in 0...240 {
            let part = DawnMotion.settle(Double(step) / 120, over: 0.8)
            #expect(part >= last - 0.001 && part < 1.002)
            last = part
        }
        #expect(abs(last - 1) < 0.0005 && DawnMotion.settle(-1, over: 0.8) == 0)
    }
}
