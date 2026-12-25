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

    /// The way iOS runs a button: without opening the app.
    @Test func aButtonReachesTheApp() async throws {
        let model = model()
        model.startRoutine()
        let before = IslandPress.handle
        defer { IslandPress.handle = before }
        IslandPress.handle = { await model.press($0, on: $1) }
        _ = try await IslandPress(.pause).perform()
        #expect(model.run?.isPaused == true)
        _ = try await IslandPress(.resume).perform()
        _ = try await IslandPress(.done, on: model.run?.current.id).perform()
        #expect(model.run?.isResting == true)
    }

    /// The real thing: iOS holds exactly one, with what goes on right now.
    @Test func iosShowsWhatGoesOn() async throws {
        try #require(ActivityAuthorizationInfo().areActivitiesEnabled)
        func live() -> [Island] { Activity<IslandActivity>.activities.filter { $0.activityState == .active || $0.activityState == .stale }.map(\.content.state) }
        /// iOS takes it over a moment later.
        func shows(_ kinds: [Island.Kind]) async throws -> Bool {
            for _ in 0..<60 {
                if live().map(\.kind) == kinds { return true }
                try await Task.sleep(for: .milliseconds(250))
            }
            return false
        }
        let model = model()
        model.island = IslandKeeper()
        model.startRoutine()
        #expect(try await shows([.task]))
        #expect(live().map(\.now.name) == ["Shower"])
        await model.press(.done, on: nil)
        #expect(try await shows([.cooldown]))
        // Everything done: it leaves the island.
        await model.press(.next, on: nil)
        await model.press(.done, on: nil)
        #expect(model.run?.isOver == true)
        #expect(try await shows([]))
        model.closeRun()
        model.saveQuick(QuickTask(name: "Tea", minutes: 5, now: .now))
        #expect(try await shows([.quick]))
        // Switched off in the settings.
        model.change { $0.live.showsTimers = false }
        #expect(try await shows([]))
    }
}
