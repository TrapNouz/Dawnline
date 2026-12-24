import DawnlineCore
import Foundation
import Testing
@testable import Dawnline

/// The rules are tested in the core. Here: the app sends its changes through them, and reads the phone's clocks right.
@MainActor @Suite struct JourneyTests {
    private func model(_ data: AppData) -> AppModel { AppModel(data: data, reminders: SampleReminders(), events: SampleEvents()) }

    @Test func tickingAToDoPaysAndANewOneDoesNot() {
        let old = TodoItem(title: "Call the dentist"), new = TodoItem(title: "Quick one")
        let model = model(AppData(todos: [old]))
        model.toggle(old)
        #expect(model.data.journey.xp == 3)
        model.saveTodo(new)
        model.toggle(new)
        #expect(model.data.journey.xp == 3)
    }

    @Test func aTaskDoneRightAwayPaysNothing() {
        let task = RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10)
        let model = model(AppData(tasks: [task], run: RoutineRun(tasks: [task], now: .now)))
        model.finish(task.id)
        #expect(model.data.run?.finished == [task.id])
        #expect(model.data.journey.xp == 0)
    }

    @Test func enoughWaterPays() {
        let task = RoutineTask(name: "Drink water", symbol: "drop.fill", minutes: 2, kind: .water(bottleML: 500, goal: 2))
        let model = model(AppData(tasks: [task]))
        model.setWater(ml: 500)
        #expect(model.data.journey.xp == 0)
        model.setWater(ml: 1000)
        #expect(model.data.journey.xp == 5)
    }

    @Test func theClockSinceThePhoneStartedGoesOn() async throws {
        let first = ClockReading.now
        try await Task.sleep(for: .milliseconds(300))
        let second = ClockReading.now
        #expect(first.uptime > 0)
        #expect((0.29...5).contains(second.uptime - first.uptime))
        #expect(abs((second.uptime - first.uptime) - second.date.timeIntervalSince(first.date)) < 0.1)
        #expect(first.boot == second.boot)
        #expect(first.boot != nil, "without it, a changed date can't be told from a new start of the phone")
    }
}
