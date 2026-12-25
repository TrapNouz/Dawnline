@testable import DawnlineCore
import Foundation
import Testing

@Suite struct HandsFreeTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let water = Sounds(names: ["water": 0.7, "rain": 0.5], loudness: -25), quiet = Sounds(names: ["music": 0.1], loudness: -60)

    private func task(_ symbol: String = "shower.fill", isHandsFree: Bool = true) -> RoutineTask {
        var task = RoutineTask(name: "Shower", symbol: symbol, minutes: 10)
        task.isHandsFree = isHandsFree
        return task
    }

    /// Plays parts of sound and silence, in seconds, with a report every 0.75 seconds as iOS gives them. Returns when the task was done, and each stage once.
    private func play(_ parts: [(isLoud: Bool, seconds: Double)], in ear: inout HandsFree) -> (done: Double?, stages: [HandsFree.Stage]) {
        var time = 0.0, end = 0.0, stages: [HandsFree.Stage] = []
        for part in parts {
            end += part.seconds
            while time < end {
                if ear.hear(part.isLoud ? water : quiet, at: start.addingTimeInterval(time)) { return (time, stages) }
                if stages.last != ear.stage { stages.append(ear.stage) }
                time += 0.75
            }
        }
        return (nil, stages)
    }

    /// The same sound from a time on, or nothing but quiet. Returns after how many seconds the task was done.
    private func quiet(from time: Double, with sound: Sounds? = nil, in ear: inout HandsFree) -> Double? {
        for step in 0..<600 where ear.hear(sound ?? quiet, at: start.addingTimeInterval(time + Double(step) * 0.75)) { return Double(step) * 0.75 }
        return nil
    }

    private func name(_ stage: HandsFree.Stage) -> String {
        switch stage {
        case .waiting: "waiting"
        case .listening: "listening"
        case .hearing: "hearing"
        case .off: "off"
        case .ending: "ending"
        }
    }

    /// The names of the stages, each once in a row.
    private func names(_ stages: [HandsFree.Stage]) -> [String] { stages.map(name).reduce(into: []) { if $0.last != $1 { $0.append($1) } } }

    @Test func aShowerEndsAMinuteAfterTheWater() throws {
        var ear = try #require(HandsFree(task()))
        let played = play([(false, 20), (true, 240), (false, 120)], in: &ear)
        let done = try #require(played.done)
        #expect(abs(done - (260 + 60)) < 4, "45 seconds of quiet and 15 to say no: \(done)")
        #expect(names(played.stages) == ["listening", "hearing", "off", "ending"])
    }

    /// Many turn the water off while they use soap.
    @Test func aPauseForTheSoapIsNotTheEnd() throws {
        var ear = try #require(HandsFree(task()))
        let played = play([(true, 90), (false, 40), (true, 60), (false, 55), (true, 60), (false, 30)], in: &ear)
        #expect(played.done == nil, "the second pause was long enough for a warning, but the water came back")
        #expect(names(played.stages) == ["listening", "hearing", "off", "hearing", "off", "ending", "hearing", "off"])
    }

    @Test func washingHandsIsNoShower() throws {
        var ear = try #require(HandsFree(task()))
        let played = play([(false, 10), (true, 20), (false, 300)], in: &ear)
        #expect(played.done == nil && ear.stage == .listening)
    }

    @Test func aSlipOfTheEarChangesNothing() throws {
        var ear = try #require(HandsFree(task()))
        // One wrong report in the quiet, and one in the middle of the water.
        let quiet = play([(false, 6), (true, 0.75), (false, 6)], in: &ear)
        #expect(names(quiet.stages) == ["listening"])
        var other = try #require(HandsFree(task()))
        let loud = play([(true, 60), (false, 0.75), (true, 60)], in: &other)
        #expect(names(loud.stages) == ["listening", "hearing"])
    }

    @Test func notYetWaitsLonger() throws {
        var ear = try #require(HandsFree(task()))
        let before = play([(true, 120), (false, 50)], in: &ear)
        #expect(before.done == nil && name(ear.stage) == "ending")
        ear.notYet()
        #expect(ear.stage == .off)
        let done = try #require(quiet(from: 171, in: &ear))
        #expect(abs(done - 105) < 4, "twice the quiet, and the warning again: \(done)")
    }

    /// Someone pauses the routine while it says that the task is done in a moment, and comes back later. They want to go on, so nothing ends right away.
    @Test func aPauseStartsTheQuietAnew() throws {
        var ear = try #require(HandsFree(task()))
        #expect(play([(true, 120), (false, 50)], in: &ear).done == nil && name(ear.stage) == "ending")
        ear.goOn()
        #expect(ear.stage == .off, "the time it named is over by now")
        let done = try #require(quiet(from: 900, in: &ear))
        #expect(abs(done - 60) < 4, "the quiet and the warning, both from the start: \(done)")
    }

    /// The water that ran before still counts after it, and it is not said to be off while it runs.
    @Test func aPauseForgetsNothingElse() throws {
        var ear = try #require(HandsFree(task()))
        #expect(play([(true, 120)], in: &ear).done == nil)
        ear.goOn()
        #expect(ear.stage == .hearing)
        #expect(ear.hear(water, at: start.addingTimeInterval(900)) == false && ear.stage == .hearing)
        #expect(quiet(from: 901, in: &ear) != nil)
    }

    /// While the phone rings, iOS takes the microphone away. That is no silence.
    @Test func timeWithoutAnEarDoesNotCount() throws {
        var ear = try #require(HandsFree(task()))
        let before = play([(true, 120), (false, 20)], in: &ear)
        #expect(before.done == nil)
        let isDone = ear.hear(quiet, at: start.addingTimeInterval(900))
        #expect(!isDone, "a call of twelve minutes")
        #expect(ear.stage == .off)
        // It came in the middle of the warning.
        var other = try #require(HandsFree(task()))
        #expect(play([(true, 120), (false, 50)], in: &other).done == nil && name(other.stage) == "ending")
        let done = try #require(quiet(from: 900, in: &other))
        #expect(abs(done - 60) < 4, "after the call the quiet starts anew: \(done)")
    }

    /// iOS opens the microphone only for an app on the screen. Someone who locks their iPhone in the cooldown before the shower would never be heard.
    @Test func itIsAwakeInTheCooldownBefore() throws {
        let stretch = RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 5), shower = task(), dress = RoutineTask(name: "Get dressed", symbol: "tshirt.fill", minutes: 5)
        var run = try #require(RoutineRun(tasks: [stretch, shower, dress], cooldown: 60, now: start))
        func now() -> String { run.toHear.map { "\($0.task.name) \($0.isNow ? "now" : "soon")" } ?? "nothing" }
        #expect(now() == "nothing", "stretching makes no sound")
        run.markDone(stretch.id, at: start.addingTimeInterval(100))
        #expect(run.isResting && now() == "Shower soon")
        run.catchUp(to: start.addingTimeInterval(161))
        #expect(now() == "Shower now")
        run.markDone(shower.id, at: start.addingTimeInterval(500))
        #expect(run.isResting && now() == "nothing")

        // Its time ran out, but the water still runs. The bath after it has to wait.
        var bath = task("bathtub.fill")
        bath.name = "Bath"
        var other = try #require(RoutineRun(tasks: [shower, bath], cooldown: 60, now: start))
        other.catchUp(to: start.addingTimeInterval(601))
        #expect(other.isResting && other.toHear?.task.id == shower.id && other.toHear?.isNow == true)
        other.catchUp(to: start.addingTimeInterval(661))
        #expect(other.toHear?.task.id == bath.id && other.toHear?.isNow == true)
        other.markDone(bath.id, at: start.addingTimeInterval(700))
        #expect(other.isOver && other.toHear == nil)
        let plain = try #require(RoutineRun(tasks: [task(isHandsFree: false)], cooldown: 60, now: start))
        #expect(plain.toHear == nil)
    }

    /// A tap that runs in the cooldown is not the shower.
    @Test func nothingCountsBeforeTheTask() throws {
        var ear = try #require(HandsFree(task(), isNow: false))
        #expect(names(play([(true, 60), (false, 90)], in: &ear).stages) == ["waiting"])
        #expect(ear.heard == 0)
        ear.begin()
        #expect(ear.stage == .listening)
        let isDone = ear.hear(quiet, at: start.addingTimeInterval(151))
        #expect(!isDone && ear.stage == .listening)
        let played = quiet(from: 152, in: &ear)
        #expect(played == nil, "it never ran")
    }

    /// While Dawnline sleeps it can't start to listen. One tap on the notification is enough.
    @Test func theNotificationAsksForATap() throws {
        let stretch = RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 5), shower = task()
        var data = AppData(tasks: [stretch, shower])
        data.run = RoutineRun(tasks: [stretch, shower], cooldown: 60, now: start)
        let calendar = Calendar(identifier: .gregorian)
        func text(_ hearing: NotificationPlan.Hearing) -> String? {
            NotificationPlan.make(for: data, now: start.addingTimeInterval(1), calendar: calendar, hearing: hearing).first { $0.title == "Shower" }?.body
        }
        #expect(text(.asleep) == "10 min, starting now. Open Dawnline so it can hear the water.")
        #expect(text(.ready(shower.id)) == "10 min, starting now.")
        #expect(text(.ready(stretch.id)) == text(.asleep))
        #expect(text(.never) == "10 min, starting now.", "without a microphone there is nothing to ask for")
        #expect(!NotificationPlan.make(for: data, now: start, calendar: calendar, hearing: .asleep).contains { $0.title == "Stretch" && $0.body.contains("Open") })
    }

    @Test func onlyWhatCanBeHeard() {
        #expect(HandsFree(task("shower.fill")) != nil && HandsFree(task("robotic.vacuum.fill"))?.sign == .vacuum && HandsFree(task("mouth.fill"))?.sign == .teeth)
        #expect(HandsFree(task("shower.fill", isHandsFree: false)) == nil, "it is off until someone switches it on")
        #expect(HandsFree(task("tshirt.fill")) == nil)
        for sign in SoundSign.allCases { #expect(IconCatalog.all.contains { SoundSign.of($0.symbol) == sign }, "\(sign) has an icon that can be picked") }
        #expect(IconCatalog.match("Brush teeth").flatMap(SoundSign.of) == .teeth && IconCatalog.match("Vacuum the floor").flatMap(SoundSign.of) == .vacuum)
    }

    /// The numbers are what iOS really said about public recordings of everyday sounds.
    @Test func whatIOSSaysAboutRealSounds() {
        func signs(_ names: [String: Double]) -> [SoundSign] {
            SoundSign.allCases.filter { sign in
                var ear = HandsFree(sign: sign)
                for step in 0..<4 { _ = ear.hear(Sounds(names: names, loudness: -30), at: start.addingTimeInterval(Double(step))) }
                return ear.stage == .hearing
            }
        }
        #expect(signs(["water": 0.63, "liquid_dripping": 0.6, "water_tap_faucet": 0.38]) == [.water], "a tap")
        #expect(signs(["water": 0.42, "rain": 0.36, "wind": 0.22]) == [.water], "rain, which is what a shower sounds like")
        #expect(signs(["toothbrush": 0.32, "writing": 0.19, "dog": 0.12, "music": 0.15]) == [.teeth])
        #expect(signs(["aircraft": 0.4, "helicopter": 0.23, "vacuum_cleaner": 0.08]) == [.vacuum], "an old one, which iOS is hardly sure about")
        #expect(signs(["waterfall": 0.17, "music": 0.12, "water": 0.13]).isEmpty, "a quiet room")
        #expect(signs(["breathing": 0.72, "wind": 0.27, "water": 0.14]).isEmpty)
        #expect(signs(["music": 0.87, "synthesizer": 0.6, "water": 0.08]).isEmpty, "a song on its own")
    }

    /// Many sing along in the shower. The music covers the water, but on its own it never sounds like it.
    @Test func musicInTheShower() throws {
        var ear = try #require(HandsFree(task()))
        let both = Sounds(names: ["music": 0.8, "water": 0.15], loudness: -15), song = Sounds(names: ["music": 0.85, "water": 0.04], loudness: -16)
        let early = quiet(from: 0, with: both, in: &ear)
        #expect(early == nil && ear.stage == .hearing, "seven minutes of shower and music")
        let done = try #require(quiet(from: 451, with: song, in: &ear))
        #expect(abs(done - 60) < 4, "the song goes on, but the water is off: \(done)")
    }

    /// A fan in the bathroom sounds a little like water, and runs on after the shower. It is softer.
    @Test func aFanIsNoShower() throws {
        let fan = Sounds(names: ["waterfall": 0.38, "water": 0.33, "mechanical_fan": 0.3], loudness: -42)
        var ear = try #require(HandsFree(task()))
        #expect(play([(true, 200)], in: &ear).done == nil)
        let done = try #require(quiet(from: 201, with: fan, in: &ear))
        #expect(abs(done - 60) < 4, "\(done)")

        // A soft shower that iOS is never sure about has nothing to be compared with, and is still heard.
        var soft = try #require(HandsFree(task()))
        let end = quiet(from: 0, with: Sounds(names: ["water": 0.36], loudness: -48), in: &soft)
        #expect(end == nil && soft.stage == .hearing)
        // Neither does it matter that the music ends, which was louder than the water.
        var loud = try #require(HandsFree(task()))
        let first = quiet(from: 0, with: Sounds(names: ["music": 0.7, "water": 0.4], loudness: -10), in: &loud)
        let second = quiet(from: 451, with: Sounds(names: ["water": 0.4], loudness: -28), in: &loud)
        #expect(first == nil && second == nil && loud.stage == .hearing)
    }

    /// Brushing takes two minutes, so nobody should wait one more. A short stop to rinse is fine.
    @Test func brushingEndsSooner() throws {
        let brush = Sounds(names: ["toothbrush": 0.2], loudness: -40)
        var ear = try #require(HandsFree(task("mouth.fill")))
        var time = 0.0
        while time < 100 {
            let isBrushing = !(50..<65).contains(time)
            let isDone = ear.hear(isBrushing ? brush : water, at: start.addingTimeInterval(time))
            #expect(!isDone)
            time += 0.75
        }
        let done = try #require(quiet(from: 100, in: &ear))
        #expect(abs(done - 30) < 3, "\(done)")
    }

    @Test func itSaysWhatComesNext() throws {
        var data = AppData(tasks: [task(), RoutineTask(name: "Get dressed", symbol: "tshirt.fill", minutes: 5)])
        let shower = data.tasks[0].id, last = data.tasks[1].id
        data.run = RoutineRun(tasks: data.tasks, cooldown: 60, now: start)
        #expect(data.heardNotice(for: shower, at: start) == nil, "it is not done yet")
        data.run?.markDone(shower, at: start.addingTimeInterval(300))
        let notice = try #require(data.heardNotice(for: shower, at: start.addingTimeInterval(300)))
        #expect(notice.title == "Shower is done" && notice.body == "Get dressed starts in 1 min.")
        #expect(notice.id.hasPrefix(NotificationPlan.runPrefix), "a tap on it opens the routine")
        data.run?.startNext(after: shower, at: start.addingTimeInterval(310))
        data.run?.markDone(last, at: start.addingTimeInterval(400))
        #expect(data.heardNotice(for: last, at: start.addingTimeInterval(400))?.body == "That was the last task.")
    }

    /// The switch is part of someone's own routine. Someone else's pack never opens the microphone.
    @Test func copiesKeepItAndPacksDoNot() throws {
        var data = AppData(tasks: [task()])
        let holiday = RoutineProfile(name: "Holiday", symbol: "sun.max.fill")
        data.save(holiday)
        data.copyTasks(from: RoutineProfile.mainID, to: holiday.id)
        #expect(data.tasks(in: holiday.id).map(\.isHandsFree) == [true])
        let pack = try #require(data.pack(OwnPack(name: "Mine", profiles: [RoutineProfile.mainID])))
        #expect(pack.routines.flatMap(\.tasks).allSatisfy { !$0.isHandsFree })
        data.add(pack, routines: [0], to: .newProfiles(withTimes: false))
        #expect(data.tasks.map(\.isHandsFree) == [true, true, false])
    }

    @Test func itIsKeptAndOldFilesStillOpen() throws {
        let saved = try JSONEncoder().encode(task()), plain = try JSONEncoder().encode(task(isHandsFree: false))
        #expect(try JSONDecoder().decode(RoutineTask.self, from: saved).isHandsFree)
        #expect(!String(decoding: plain, as: UTF8.self).contains("handsFree"), "a file without it looks like before")
        #expect(try !JSONDecoder().decode(RoutineTask.self, from: plain).isHandsFree)
    }
}
