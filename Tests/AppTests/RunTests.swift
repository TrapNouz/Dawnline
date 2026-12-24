import DawnlineCore
import Foundation
import Testing
@testable import Dawnline

@MainActor @Suite struct RunTests {
    private let tasks = [RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10), RoutineTask(name: "Breakfast", symbol: "fork.knife", minutes: 15)]

    private func model() -> AppModel {
        AppModel(data: AppData(tasks: tasks, run: RoutineRun(tasks: tasks, cooldown: 60, now: .now)), reminders: SampleReminders(), events: SampleEvents())
    }

    /// "Start now" comes where "Done" was. The second tap of a double tap must not skip the cooldown.
    @Test func aDoubleTapOnDoneKeepsTheCooldown() async throws {
        let model = model()
        model.finish(tasks[0].id)
        model.startNext(after: tasks[0].id)
        #expect(model.data.run?.isResting == true)
        try await Task.sleep(for: .milliseconds(450))
        model.startNext(after: tasks[0].id)
        #expect(model.data.run?.isResting == false)
        #expect(model.data.run?.index == 1)
    }

    @Test func aTaskWhoseTimeRanOutCanBeConfirmed() {
        let model = AppModel(data: AppData(tasks: tasks, run: RoutineRun(tasks: tasks, cooldown: 60, now: .now.addingTimeInterval(-610))), reminders: SampleReminders(), events: SampleEvents())
        model.finish(tasks[0].id)
        #expect(model.data.run?.finished == [tasks[0].id])
        #expect(model.data.run?.isResting == true)
        #expect(model.data.run?.index == 0)
    }

    @Test func aDoubleTapOnResumeDoesNotFinishTheTask() async throws {
        let model = model()
        model.pauseRun()
        #expect(model.data.run?.isPaused == true)
        try await Task.sleep(for: .milliseconds(450))
        model.resumeRun()
        model.finish(tasks[0].id)
        #expect(model.data.run?.isPaused == false)
        #expect(model.data.run?.isResting == false)
        #expect(model.data.run?.index == 0)
    }
}
