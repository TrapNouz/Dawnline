import Foundation
import Testing
@testable import DawnlineCore

@Suite struct IslandFaceTests {
    let now = Date(timeIntervalSince1970: 1_798_000_000)
    private func later(_ seconds: Double) -> Date { now.addingTimeInterval(seconds) }
    private let shower = RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10), dress = RoutineTask(name: "Get dressed", symbol: "tshirt.fill", minutes: 5)
    private let water = RoutineTask(name: "Drink water", symbol: "drop.fill", minutes: 2, kind: .water(bottleML: 500, goal: 4))

    private func island(_ edit: (inout AppData) -> Void = { _ in }, at seconds: Double = 5, tasks: [RoutineTask]? = nil) throws -> Island {
        var data = AppData(tasks: tasks ?? [water, shower, dress])
        data.run = RoutineRun(tasks: data.tasks, cooldown: 60, now: now)
        edit(&data)
        return try #require(data.island(at: later(seconds), calendar: Calendar(identifier: .gregorian)))
    }

    @Test func aTask() throws {
        let face = IslandFace(try island())
        #expect(face.title == "Drink water" && face.detail == "then Shower" && face.isWater && face.symbol == "drop.fill")
        #expect(face.clock == .down(from: now, to: later(120)) && !face.clock.isLong)
        #expect(face.pieces == [.filling(from: now, to: later(120)), .filling(from: later(180), to: later(780)), .filling(from: later(840), to: later(1140))])
        #expect(face.buttons == [.done, .pause] && face.rings.isEmpty && face.place == "routine")
    }

    @Test func theLastTaskAndTheCooldown() throws {
        let last = IslandFace(try island { $0.run?.catchUp(to: later(850)) })
        #expect(last.title == "Get dressed" && last.detail == "Your last task" && last.pieces.prefix(2) == [.full, .full] && last.pieces.count == 3)
        let rest = IslandFace(try island({ $0.run?.markDone(water.id, at: later(40)) }, at: 41))
        #expect(rest.title == "Cooldown" && rest.detail == "Shower is next" && rest.buttons == [.next, .pause])
        #expect(rest.pieces == [.full, .filling(from: later(100), to: later(700)), .filling(from: later(760), to: later(1060))], "a cooldown has no piece of its own")
    }

    @Test func aPauseStandsStill() throws {
        let face = IslandFace(try island({ $0.run?.pause(at: later(30)) }, at: 900))
        #expect(face.title == "Paused" && face.detail == "Drink water" && face.clock == .still("1:30") && face.buttons == [.resume])
        #expect(face.pieces == [.still(0.25), .still(0), .still(0)], "nothing may fill up by itself")
        let rest = IslandFace(try island({ data in
            data.run?.markDone(water.id, at: later(40))
            data.run?.pause(at: later(50))
        }, at: 60))
        #expect(rest.detail == "Cooldown" && rest.pieces == [.full, .still(0), .still(0)])
    }

    /// Its time is over and the app sleeps. From here on it only says what is true at any moment.
    @Test func onceNobodyKnowsWhatIsGoingOn() throws {
        let island = try island(), face = IslandFace(island, isOutdated: true)
        #expect(face.title == "Your routine" && face.detail.hasPrefix("until ") && face.pieces.isEmpty)
        #expect(face.clock == .down(from: later(120), to: later(1140)))
        #expect(face.rings.map(\.name) == ["Drink water", "Shower", "Get dressed"])
        #expect(face.rings.map(\.start) == [now, later(180), later(840)], "each ring waits for its turn")
        #expect(face.buttons == [.done, .pause])
        let rest = IslandFace(try self.island({ $0.run?.markDone(water.id, at: later(40)) }, at: 41), isOutdated: true)
        #expect(rest.rings.map(\.name) == ["Shower", "Get dressed"])
        let last = IslandFace(try self.island({ $0.run?.catchUp(to: later(850)) }, at: 850), isOutdated: true)
        #expect(last.rings.isEmpty && last.clock == .none && last.buttons == [.done])
        #expect(IslandFace(try self.island(tasks: (0..<20).map { RoutineTask(name: "\($0)", symbol: "star", minutes: 5) }), isOutdated: true).rings.count == 6)
    }

    @Test func quickTasks() throws {
        var data = AppData()
        let pizza = QuickTask(name: "Pizza", symbol: "fork.knife", end: later(300), now: now), tea = QuickTask(name: "Tea", symbol: "mug.fill", end: later(5000), now: now)
        data.save(tea)
        data.save(pizza)
        let island = try #require(data.island(at: now, calendar: .current)), face = IslandFace(island), over = IslandFace(island, isOutdated: true)
        #expect(face.title == "Pizza" && face.detail.hasPrefix("until ") && face.buttons == [.done, .more] && face.subject == pizza.id && face.place == "quick")
        #expect(face.pieces == [.filling(from: now, to: later(300))])
        #expect(over.detail == "Time is up" && over.clock == .still("0:00") && over.rings.map(\.name) == ["Tea"] && over.subject == pizza.id)
        data.removeQuick(pizza.id)
        #expect(IslandFace(try #require(data.island(at: now, calendar: .current))).clock.isLong)
    }

    @Test func aTrackedTime() throws {
        var data = AppData(tasks: [shower])
        data.startTrack(of: shower.id, now: now)
        let going = IslandFace(try #require(data.island(at: later(9), calendar: .current)))
        #expect(going.title == "Shower" && going.detail == "10 min in your routine" && going.clock == .up(since: now) && going.buttons == [.done])
        data.finishTrack(now: later(452))
        let done = IslandFace(try #require(data.island(at: later(460), calendar: .current)))
        #expect(done.title == "Shower took" && done.clock == .still("7:32") && done.buttons == [.use, .keep] && done.symbol == "checkmark" && done.usual == "10 min")
    }

    @Test func whatIsLeftAndTheEnd() {
        let step = Island.Step(name: "Call the dentist", symbol: "phone.fill", start: now, end: later(9000))
        let left = IslandFace(Island(kind: .left(3, done: 5), now: step)), one = IslandFace(Island(kind: .left(1, done: 0), now: step))
        #expect(left.title == "3 tasks left today" && left.detail == "Next: Call the dentist" && left.clock == .part(0.625, count: 3) && left.place == "todo")
        #expect(one.title == "1 task left today" && one.clock == .part(0, count: 1) && one.buttons.isEmpty)
        #expect(IslandFace(Island(kind: .left(3, done: 5), now: step), isOutdated: true).title == "A new day")
        let all = IslandFace(Island(kind: .finished(5, of: 5), now: step)), some = IslandFace(Island(kind: .finished(4, of: 5), now: step))
        #expect(all.title == "Routine complete" && all.detail == "5 of 5 tasks" && all.clock == .none)
        #expect(some.title == "Done for today" && some.detail == "4 of 5 tasks")
    }
}
