@testable import DawnlineCore
import Foundation
import Testing

@Suite struct HandsFreeTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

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
                if ear.hear(part.isLoud, at: start.addingTimeInterval(time)) { return (time, stages) }
                if stages.last != ear.stage { stages.append(ear.stage) }
                time += 0.75
            }
        }
        return (nil, stages)
    }

    /// Nothing but quiet from a time on. Returns after how many seconds the task was done.
    private func quiet(from time: Double, in ear: inout HandsFree) -> Double? {
        for step in 0..<600 where ear.hear(false, at: start.addingTimeInterval(time + Double(step) * 0.75)) { return Double(step) * 0.75 }
        return nil
    }

    private func name(_ stage: HandsFree.Stage) -> String {
        switch stage {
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
        #expect(ear.hear(true, at: start.addingTimeInterval(900)) == false && ear.stage == .hearing)
        #expect(quiet(from: 901, in: &ear) != nil)
    }

    /// While the phone rings, iOS takes the microphone away. That is no silence.
    @Test func timeWithoutAnEarDoesNotCount() throws {
        var ear = try #require(HandsFree(task()))
        let before = play([(true, 120), (false, 20)], in: &ear)
        #expect(before.done == nil)
        let isDone = ear.hear(false, at: start.addingTimeInterval(900))
        #expect(!isDone, "a call of twelve minutes")
        #expect(ear.stage == .off)
        // It came in the middle of the warning.
        var other = try #require(HandsFree(task()))
        #expect(play([(true, 120), (false, 50)], in: &other).done == nil && name(other.stage) == "ending")
        let done = try #require(quiet(from: 900, in: &other))
        #expect(abs(done - 60) < 4, "after the call the quiet starts anew: \(done)")
    }

    @Test func onlyWhatCanBeHeard() {
        #expect(HandsFree(task("shower.fill")) != nil && HandsFree(task("robotic.vacuum.fill"))?.sign == .vacuum)
        #expect(HandsFree(task("shower.fill", isHandsFree: false)) == nil, "it is off until someone switches it on")
        #expect(HandsFree(task("mouth.fill")) == nil, "iOS does not know the sound of brushing teeth")
        #expect(HandsFree(task("tshirt.fill")) == nil)
        for sign in SoundSign.allCases { #expect(IconCatalog.all.contains { SoundSign.of($0.symbol) == sign }, "\(sign) has an icon that can be picked") }
    }

    /// The numbers are what iOS really said about public recordings.
    @Test func whatIOSSaysAboutRealSounds() {
        let pouring = ["water": 0.63, "liquid_dripping": 0.6, "water_tap_faucet": 0.38], rain = ["water": 0.42, "rain": 0.36, "wind": 0.22]
        let noise = ["waterfall": 0.17, "music": 0.12, "water": 0.13], silence = ["music": 0.16, "waterfall": 0.14], teeth = ["saw": 0.39, "writing": 0.35, "water": 0.27]
        #expect(SoundSign.water.isHeard(in: pouring) && SoundSign.water.isHeard(in: rain))
        for other in [noise, silence, teeth] { #expect(!SoundSign.water.isHeard(in: other)) }
        #expect(SoundSign.vacuum.isHeard(in: ["vacuum_cleaner": 0.89]) && !SoundSign.vacuum.isHeard(in: pouring))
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

    @Test func itIsKeptAndOldFilesStillOpen() throws {
        let saved = try JSONEncoder().encode(task()), plain = try JSONEncoder().encode(task(isHandsFree: false))
        #expect(try JSONDecoder().decode(RoutineTask.self, from: saved).isHandsFree)
        #expect(!String(decoding: plain, as: UTF8.self).contains("handsFree"), "a file without it looks like before")
        #expect(try !JSONDecoder().decode(RoutineTask.self, from: plain).isHandsFree)
    }
}
