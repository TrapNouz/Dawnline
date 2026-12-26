import Foundation
import Testing
@testable import DawnlineCore

@Suite struct TimeTrackTests {
    let now = Date(timeIntervalSince1970: 1_798_000_000)
    let calendar = Calendar(identifier: .gregorian)
    private func later(_ seconds: Double) -> Date { now.addingTimeInterval(seconds) }
    private func skincare(_ seconds: Int = 600) -> RoutineTask {
        var task = RoutineTask(name: "Skincare", symbol: "face.smiling", minutes: 10)
        task.length = seconds
        return task
    }

    @Test func aTaskCanHaveSeconds() {
        var task = RoutineTask(name: "Skincare", symbol: "drop.fill", minutes: 10)
        #expect(task.length == 600 && task.duration == 600 && task.lengthText == "10 min")
        task.length = 452
        #expect(task.minutes == 7 && task.duration == 452 && task.lengthText == "7 min 32 sec")
        task.minutes = 7
        #expect(task.length == 420, "whole minutes have no seconds left over")
        task.length = 25
        #expect(task.minutes == 0 && task.lengthText == "25 sec")
        task.length = 0
        #expect(task.length == RoutineTask.shortest)
        task.length = 99_999
        #expect(task.length == 180 * 60)
    }

    @Test func minusAndPlusGoToWholeMinutes() {
        for (length, less, more) in [(600, 540, 660), (452, 420, 480), (80, 60, 120), (60, 60, 120), (25, 60, 60), (5, 60, 60), (10_800, 10_740, 10_800), (10_799, 10_740, 10_800)] {
            #expect(RoutineTask.wholeMinute(from: length, up: false) == less, "minus from \(length)")
            #expect(RoutineTask.wholeMinute(from: length, up: true) == more, "plus from \(length)")
        }
    }

    @Test func aSlipIsNoTime() {
        let task = skincare()
        var data = AppData(tasks: [task])
        #expect(!data.isTracking)
        data.startTrack(of: task.id, now: now)
        #expect(data.isTracking)
        data.finishTrack(now: later(4.5))
        #expect(data.track == nil, "nobody does a task in four seconds")
        data.startTrack(of: task.id, now: now)
        data.finishTrack(now: later(5))
        #expect(data.track?.seconds(at: later(60)) == 5 && !data.isTracking && data.trackedTask != nil)
    }

    @Test func theClockShowsEverySecondOnce() {
        // The page looks at it once a second, and those moments are not exact.
        for start in stride(from: 0.0, to: 1, by: 0.0137) {
            let track = TimeTrack(task: UUID(), start: now.addingTimeInterval(start))
            let shown = (0..<200).map { track.seconds(at: Date(timeIntervalSinceReferenceDate: track.start.timeIntervalSinceReferenceDate + Double($0))) }
            #expect(shown == Array(0..<200))
        }
    }

    @Test func shortTasksEarnTheirShare() {
        #expect([600, 452, 300, 120, 60, 45, 25].map { Journey.worth(skincare($0)) } == [10, 10, 10, 4, 2, 1, 0], "two for a minute, whatever its seconds")
    }

    @Test func itIsSavedAndOldFilesStillOpen() throws {
        let exact = skincare(452), whole = skincare(600)
        #expect(try JSONDecoder().decode(RoutineTask.self, from: JSONEncoder().encode(exact)) == exact)
        let text = String(decoding: try JSONEncoder().encode(whole), as: UTF8.self)
        #expect(!text.contains("moreSeconds"), "nothing new in the file of someone who never tracks")
        #expect(try JSONDecoder().decode(RoutineTask.self, from: Data(text.utf8)).length == 600)
        var data = AppData(tasks: [exact])
        data.startTrack(of: exact.id, now: now)
        let file = DataFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("dawnline-\(UUID().uuidString).json"))
        try file.save(data)
        #expect(try file.load() == data)
    }

    @Test func theRoutineTakesTheTrackedTime() {
        let task = skincare(), other = RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 8)
        var data = AppData(tasks: [task, other])
        data.startTrack(of: task.id, now: now)
        #expect(data.trackedTask?.id == task.id)
        #expect(data.track?.seconds(at: later(192.7)) == 192)
        data.finishTrack(now: later(452.4))
        data.finishTrack(now: later(500))
        #expect(data.track?.seconds(at: later(900)) == 452, "the clock stands still once it is done")
        #expect(data.tasks[0].length == 600, "nothing changes before the answer")
        data.answerTrack(uses: true, now: later(900))
        #expect(data.tasks.map(\.length) == [452, 480])
        #expect(data.track == nil)

        data.startTrack(of: task.id, now: now)
        data.finishTrack(now: later(100))
        data.answerTrack(uses: false, now: later(110))
        #expect(data.tasks[0].length == 452 && data.track == nil)
        data.startTrack(of: UUID(), now: now)
        #expect(data.track == nil)
    }

    @Test func aForgottenOneRemindsAndThenGoes() {
        let task = skincare()
        var data = AppData(tasks: [task])
        data.startTrack(of: task.id, now: now)
        let plan = NotificationPlan.make(for: data, now: later(60), calendar: calendar)
        #expect(plan.map(\.title) == ["Still doing Skincare?"])
        #expect(plan.first?.trigger == .at(later(1200)))
        #expect(NotificationPlan.make(for: data, now: later(1300), calendar: calendar).isEmpty)
        data.finishTrack(now: later(300))
        #expect(NotificationPlan.make(for: data, now: later(301), calendar: calendar).isEmpty)
        // The answer can wait for a day.
        var early = data, late = data
        let isEarly = early.forgetTrack(now: later(80_000)), isLate = late.forgetTrack(now: later(90_000))
        #expect(!isEarly && isLate && early.track != nil && late.track == nil)
        // One that is never finished goes after the longest a task can take.
        data.startTrack(of: task.id, now: now)
        let isShort = data.forgetTrack(now: later(10_000)), isLong = data.forgetTrack(now: later(10_900))
        #expect(!isShort && isLong)
        // So does one whose task was deleted.
        data.startTrack(of: task.id, now: now)
        data.tasks = []
        let isGone = data.forgetTrack(now: later(5))
        #expect(isGone && data.track == nil)
    }

    @Test func theReminderComesInTime() {
        let track = TimeTrack(task: UUID(), start: now)
        #expect(track.reminder(for: skincare(60)) == later(660), "ten minutes more for a short one")
        #expect(track.reminder(for: skincare(1800)) == later(3600), "twice the time for a long one")
        #expect(track.reminder(for: skincare(6000)) == nil, "it would end before that")
    }

    @Test func exactTimesGoIntoPacksAndProfiles() throws {
        var data = AppData(tasks: [skincare(452), skincare(25), skincare(600)])
        let pack = Pack(name: "Evening", routines: [.init(name: "Evening", symbol: "moon.fill", tasks: data.tasks)])
        #expect(pack.routines[0].minutes == 18, "all together, rounded up")
        let read = try Pack(fileData: pack.fileData())
        #expect(read.routines[0].tasks.map(\.length) == [452, 25, 600])
        // An earlier version only knows whole minutes.
        let text = String(decoding: try pack.fileData(), as: UTF8.self)
        #expect(text.contains("\"minutes\" : 7") && text.contains("\"seconds\" : 32"))
        for wrong in ["-5", "75", "99999999"] { #expect(try Pack(fileData: Data(text.replacingOccurrences(of: "\"seconds\" : 32", with: "\"seconds\" : \(wrong)").utf8)).routines[0].tasks[0].length == 420) }
        data.add(read, routines: [0], to: .tasks(of: RoutineProfile.mainID, replacing: true))
        #expect(data.tasks.map(\.length) == [452, 25, 600])
        let other = RoutineProfile(name: "Work", symbol: "briefcase.fill")
        data.save(other)
        data.copyTasks(from: RoutineProfile.mainID, to: other.id)
        #expect(data.tasks(in: other.id).map(\.length) == [452, 25, 600])
    }

    @Test func exactTimesStandInTheNote() throws {
        for (text, length) in [("(7 min 32 sec)", 452), ("(40 sec)", 40), ("(5 min, weekdays)", 300), ("(90 min)", 5400), ("(0 min)", 60), ("(1 minute 5 seconds)", 65), ("(500 min)", 10_800)] {
            #expect(RoutineLine("- Skincare \(text)")?.length == length, "\(text)")
        }
        #expect(RoutineLine("- Skincare (7 min 32 sec)")?.head == "- Skincare (7 min 32 sec)")
        #expect(RoutineLine("- Call (32 sec 7 min)")?.name == "Call (32 sec 7 min)", "what it does not understand belongs to the name")
        #expect(RoutineLine("- Call (7 min 32)")?.name == "Call (7 min 32)")
    }

    /// Any time of one's own, down to the second.
    @Test func aCustomTime() {
        #expect(RoutineTask.length(minutes: 5, seconds: 30) == 330 && RoutineTask.length(minutes: 5, seconds: 31) == 331)
        #expect(RoutineTask.length(minutes: 0, seconds: 0) == RoutineTask.shortest)
        #expect(RoutineTask.length(minutes: 180, seconds: 20) == RoutineTask.longest)
        #expect(RoutineTask.length(minutes: 60, seconds: 5, upTo: 3600) == 3600)
        var task = RoutineTask(name: "Tea", symbol: "cup.and.saucer", minutes: 1)
        task.length = RoutineTask.length(minutes: 5, seconds: 31)
        #expect(task.length == 331 && task.lengthText == "5 min 31 sec")
    }

    /// Saved while its time was running already: the time counts from when it began.
    @Test func aNewTaskThatIsAlreadyBeingDone() {
        let began = Date(timeIntervalSinceReferenceDate: 820_000_000), task = RoutineTask(name: "Tea", symbol: "cup.and.saucer", minutes: 10)
        var data = AppData(tasks: [task])
        data.startTrack(of: task.id, now: began)
        #expect(data.isTracking && data.track?.seconds(at: began + 40) == 40)
        data.finishTrack(now: began + 95)
        data.answerTrack(uses: true, now: began + 100)
        #expect(data.tasks[0].length == 95 && data.track == nil)
    }
}
