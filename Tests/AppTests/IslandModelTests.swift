import ActivityKit
import DawnlineCore
import Foundation
import Testing
@testable import Dawnline

@MainActor @Suite struct IslandModelTests {
    private func model(_ edit: (inout AppData) -> Void = { _ in }) -> AppModel {
        var data = AppData(tasks: [RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10), RoutineTask(name: "Get dressed", symbol: "tshirt.fill", minutes: 5)])
        data.hasSeenIntro = true
        data.running.cooldown = 60
        edit(&data)
        return AppModel(data: data, reminders: SampleReminders())
    }

    @Test func itsButtonsChangeTheRoutine() async {
        let model = model()
        model.startRoutine()
        await model.press(.pause, on: nil)
        #expect(model.run?.isPaused == true)
        await model.press(.resume, on: nil)
        #expect(model.run?.isPaused == false)
        await model.press(.done, on: nil)
        #expect(model.run?.isResting == true && model.run?.finished.count == 1)
        await model.press(.next, on: nil)
        #expect(model.run?.current.name == "Get dressed" && model.run?.isResting == false)
    }

    @Test func itsButtonsForAQuickTask() async {
        let tea = QuickTask(name: "Tea", minutes: 5, now: .now), model = model { $0.save(tea) }
        await model.press(.more, on: tea.id)
        #expect(abs((model.data.quick.first?.end.timeIntervalSinceNow ?? 0) - 600) < 5)
        await model.press(.done, on: tea.id)
        #expect(model.data.quick.isEmpty)
    }

    /// The real thing: iOS holds exactly one, with what goes on right now.
    @Test func iosShowsWhatGoesOn() async throws {
        try #require(ActivityAuthorizationInfo().areActivitiesEnabled)
        func live() -> [Island] { Activity<IslandActivity>.activities.filter { $0.activityState == .active || $0.activityState == .stale }.map(\.content.state) }
        let model = model()
        model.island = IslandKeeper()
        model.startRoutine()
        await model.island?.settle()
        #expect(live().map(\.now.name) == ["Shower"])
        await model.press(.done, on: nil)
        #expect(live().map(\.kind) == [.cooldown])
        // Everything done: it leaves the island.
        await model.press(.next, on: nil)
        await model.press(.done, on: nil)
        #expect(model.run?.isOver == true)
        #expect(live().isEmpty)
        // Switched off in the settings.
        model.closeRun()
        model.saveQuick(QuickTask(name: "Tea", minutes: 5, now: .now))
        await model.island?.settle()
        #expect(live().map(\.now.name) == ["Tea"])
        model.change { $0.live.showsTimers = false }
        await model.island?.settle()
        #expect(live().isEmpty)
    }
}
