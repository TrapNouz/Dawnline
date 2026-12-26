import Foundation
import Testing
@testable import DawnlineCore

@Suite struct InkTests {
    private let start = Date(timeIntervalSinceReferenceDate: 820_000_000)
    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    private func routine(cooldown: Int = 60) -> RoutineRun {
        RoutineRun(tasks: [RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 5), RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10), RoutineTask(name: "Breakfast", symbol: "fork.knife", minutes: 2)], cooldown: cooldown, now: start)!
    }

    @Test func emptyAndFullShowNoWaves() {
        for seconds in stride(from: 0.0, to: 30, by: 0.7) {
            for x in stride(from: 0.0, through: 440, by: 11) {
                #expect(InkSurface(level: 0, swell: 3.4, seconds: seconds).y(at: x, width: 440, height: 956) > 956)
                #expect(InkSurface(level: 1, swell: 3.4, seconds: seconds).y(at: x, width: 440, height: 956) < 0)
            }
        }
        #expect(abs(InkSurface(level: 0.5).y(at: 100, width: 440, height: 956) - 478) < 0.01)
        // On a small picture everything is as small as the picture.
        #expect(abs(InkSurface(level: 0, swell: 10, seconds: 4).y(at: 11, width: 110, height: 239) - InkSurface(level: 0, swell: 10, seconds: 4).y(at: 44, width: 440, height: 956) / 4) < 0.01)
    }

    /// Empty, not one line shows. Full, they are spread over all of the screen, and at rest none of them crosses another.
    @Test func theLinesFillTheScreen() {
        let empty = InkSurface(level: 0, swell: 3.4, seconds: 5), full = InkSurface(level: 1, swell: 3.4, seconds: 5)
        for number in 0..<InkSurface.lines {
            #expect(empty.line(number, at: 220, width: 440, height: 956) > 956)
            #expect((0...1).contains(InkSurface.strength(of: number)))
        }
        for x in stride(from: 0.0, through: 440, by: 44) {
            let heights = (0..<InkSurface.lines).map { full.line($0, at: x, width: 440, height: 956) }
            #expect(heights[0] < 0 && heights.last! > 900)
            for (above, below) in zip(heights, heights.dropFirst()) { #expect(below > above) }
        }
        #expect(abs(InkSurface(level: 0.5, swell: 3).line(0, at: 100, width: 440, height: 956) - InkSurface(level: 0.5, swell: 3).y(at: 100, width: 440, height: 956)) < 0.001)
    }

    @Test func aTaskFillsItAndTheCooldownDrainsIt() {
        var run = routine()
        #expect(InkMotion.level(of: run, at: at(0)) == 0 && InkMotion.level(of: run, at: at(150)) == 0.5 && InkMotion.level(of: run, at: at(299)) > 0.99)
        run.catchUp(to: at(301))
        #expect(run.isResting && InkMotion.level(of: run, at: at(300)) == 1 && InkMotion.level(of: run, at: at(330)) == 0.5)
        run.catchUp(to: at(361))
        #expect(run.current.name == "Shower" && InkMotion.level(of: run, at: at(361)) < 0.01)
    }

    @Test func doneFillsTheScreenInOneGo() {
        var run = routine(), motion = InkMotion(run: run)
        run.markDone(run.current.id, at: at(100))
        motion.follow(run, at: at(100))
        #expect(motion.finished?.name == "Stretch")
        let first = motion.pose(at: at(100)), full = motion.pose(at: at(100.9)), then = motion.pose(at: at(102.2))
        #expect(abs(first.surface.level - 1.0 / 3) < 0.01 && first.name == 1 && first.words == 0 && first.tick == 0)
        #expect(full.surface.level == 1 && full.tick == 1 && full.name == 1 && full.words == 0)
        #expect(abs(then.surface.level - InkMotion.level(of: run, at: at(102.2))) < 0.001 && then.words == 1 && then.name == 0)
        #expect(motion.pose(at: at(100.1)).surface.swell > 20 && motion.pose(at: at(103)).surface.swell < 3.6)
        motion.rest()
        #expect(motion.finished == nil && motion.movedAt == nil && motion.pose(at: at(110)).surface.level == InkMotion.level(of: run, at: at(110)))
    }

    /// Nobody was there. The screen is full already, so there is no tick and nothing jumps.
    @Test func aTaskThatRunsOutHasNoTick() {
        var run = routine(), motion = InkMotion(run: run)
        run.catchUp(to: at(300.2))
        motion.follow(run, at: at(300.2))
        #expect(motion.finished == nil && motion.pose(at: at(300.2)).surface.level > 0.99 && motion.pose(at: at(300.3)).tick == 0)
    }

    @Test func aPauseHoldsIt() {
        var run = routine(), motion = InkMotion(run: run)
        run.pause(at: at(60))
        motion.follow(run, at: at(60))
        #expect(abs(motion.pose(at: at(500)).surface.level - 0.2) < 0.001 && motion.pose(at: at(500)).surface.swell < 1.3)
        run.resume(at: at(500))
        motion.follow(run, at: at(500))
        #expect(abs(motion.pose(at: at(500.1)).surface.level - 0.2) < 0.01)
        #expect(abs(motion.pose(at: at(530)).surface.level - 0.3) < 0.001)
    }

    @Test func atTheEndItLeaves() {
        var run = routine(), motion = InkMotion(run: nil)
        #expect(motion.pose(at: at(0)).surface.level == 0)
        motion.follow(run, at: at(0))
        #expect(motion.pose(at: at(0)).here == 0 && motion.pose(at: at(0.5)).here == 1)
        // The button turns into a line first, and that falls down.
        #expect(motion.pose(at: at(0)).fall == .init(flat: 0, drop: 0) && motion.pose(at: at(0.35)).fall?.flat == 1 && motion.pose(at: at(0.35)).fall?.drop == 0)
        #expect(motion.pose(at: at(0.65)).fall!.drop > 0.9 && motion.pose(at: at(0.67)).fall == nil && motion.pose(at: at(0.67)).surface.swell > 20)
        #expect(motion.pose(at: at(0.4)).words == 0 && motion.pose(at: at(0.9)).words == 1)
        run.markDone(run.current.id, at: at(100))
        var done = motion, left = motion
        done.follow(nil, isDone: true, at: at(100))
        left.follow(nil, at: at(100))
        #expect(done.isLeaving && done.finished?.name == "Stretch" && done.pose(at: at(101)).surface.level == 1 && done.pose(at: at(101)).tick == 1 && done.pose(at: at(102)).here == 0)
        #expect(left.isLeaving && left.finished == nil && left.pose(at: at(100.6)).surface.level == 0 && left.pose(at: at(100.6)).here == 0)
        #expect(done.leavesAt == at(101.9) && left.leavesAt == at(100.55) && motion.leavesAt == nil)
        done.rest()
        #expect(done.run == nil)
        // The next one starts from an empty screen.
        done.follow(RoutineRun(tasks: run.tasks, now: at(200)), at: at(200))
        #expect(!done.isLeaving && done.pose(at: at(200)).surface.level == 0)
    }

    /// A whole routine in which someone does everything there is to do. From one picture to the next the ink never jumps.
    @Test(arguments: [0, 30, 60]) func nothingEverJumps(cooldown: Int) {
        var run = routine(cooldown: cooldown), motion = InkMotion(run: nil), last: Double?, ends: Date?
        motion.follow(run, at: at(0))
        for frame in 0..<(60 * 1300) {
            let time = Double(frame) / 60, now = at(time), before = run
            switch frame {
            case 60 * 40: run.pause(at: now)
            case 60 * 55: run.resume(at: now)
            case 60 * 90: run.markDone(run.current.id, at: now)
            case 60 * 95: if run.isResting { run.startNext(after: run.current.id, at: now) }
            case 60 * 95 + 20: run.pause(at: now)
            case 60 * 96: run.resume(at: now)
            case 60 * 1100: if !run.isOver { run.markDone(run.current.id, at: now) }
            default: run.catchUp(to: now)
            }
            if run != before { motion.follow(run.isOver ? nil : run, isDone: run.isOver && run.finished.contains(run.current.id), at: now) }
            if run.isOver, ends == nil { ends = motion.leavesAt }
            let pose = motion.pose(at: now)
            #expect((0...1).contains(pose.surface.level) && (0...1).contains(pose.tick) && (0...1).contains(pose.words) && (0...1).contains(pose.here) && pose.surface.swell < 60)
            if let last { #expect(abs(pose.surface.level - last) < 0.11, "at \(time) with a cooldown of \(cooldown)") }
            last = pose.surface.level
            if let ends, now > ends { break }
        }
        #expect(run.isOver && motion.isLeaving)
    }

    @Test func withoutMotionOnlyTheTimeMovesIt() {
        var run = routine(), motion = InkMotion(run: run)
        run.markDone(run.current.id, at: at(100))
        motion.follow(run, at: at(100))
        let pose = motion.pose(at: at(100.1), isStill: true)
        #expect(pose.surface.swell == 0 && pose.tick == 0 && pose.words == 1 && pose.name == 0 && pose.surface.level > 0.99)
        motion.follow(nil, isDone: true, at: at(110))
        #expect(motion.pose(at: at(110), isStill: true).here == 0)
    }

    /// The small pictures go round and round. Where a round ends, the next one begins just like that.
    @Test func thePicturesOfTheThemesGoRound() {
        let first = ThemeRound(at: 0), end = ThemeRound(at: 0.9999)
        #expect(abs(first.light - end.light) < 0.01 && first.light == 0 && ThemeRound(at: 0.75).light == 1)
        #expect(first.sunlight < 0.01 && end.sunlight < 0.01 && ThemeRound(at: 0.5).sunlight == 1)
        #expect(first.ink.level < 0.01 && end.ink.level < 0.01 && ThemeRound(at: 0.62).ink.level > 0.99 && ThemeRound(at: 0.62).tick == 1)
        #expect(ThemeRound(at: 3.25) == ThemeRound(at: 0.25))
        var last = ThemeRound(at: 0)
        for step in 1...282 {
            let now = ThemeRound(at: Double(step) / 282.0001)
            #expect(abs(now.light - last.light) < 0.07 && abs(now.sun - last.sun) < 0.05 || now.sunlight < 0.05)
            #expect(abs(now.ink.level - last.ink.level) < 0.05)
            last = now
        }
    }

    @Test func linesAtNight() throws {
        var data = AppData()
        #expect(data.look(isDark: true) == .dawn, "off until someone wants it")
        data.linesAtNight = true
        #expect(data.look(isDark: false) == .dawn && data.look(isDark: true) == .ink)
        #expect(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data)).linesAtNight)
        // Someone who chose another theme keeps it by day and by night.
        data.look = .classic
        #expect(data.look(isDark: true) == .classic)
        data.look = .ink
        #expect(data.look(isDark: false) == .ink)
    }
}
