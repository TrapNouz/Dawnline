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

    /// The result comes there too. The second tap must neither close it nor start all over.
    @Test func aDoubleTapOnTheLastTaskKeepsTheResult() async throws {
        let last = [tasks[0]]
        let model = AppModel(data: AppData(tasks: last, run: RoutineRun(tasks: last, cooldown: 60, now: .now)), reminders: SampleReminders(), events: SampleEvents())
        model.finish(last[0].id)
        for startsAgain in [true, false] {
            model.leaveResult(startsAgain: startsAgain)
            #expect(model.data.run?.isOver == true)
            #expect(model.data.run?.finished == [last[0].id])
        }
        try await Task.sleep(for: .milliseconds(1100))
        model.leaveResult()
        #expect(model.data.run == nil)
    }

    /// Once the result has been there for a while, "I did it" and "Close" can follow each other quickly.
    @Test func theResultClosesRightAfterTheLastAnswer() {
        let last = [tasks[0]]
        let model = AppModel(data: AppData(tasks: last, run: RoutineRun(tasks: last, cooldown: 60, now: .now.addingTimeInterval(-605))), reminders: SampleReminders(), events: SampleEvents())
        model.finish(last[0].id)
        #expect(model.data.run?.isOver == true)
        #expect(model.data.run?.finished == [last[0].id])
        model.leaveResult()
        #expect(model.data.run == nil)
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

@MainActor @Suite struct SeveralRoutinesTests {
    private let evening = DayRoutine(name: "Evening")

    /// Shower in the morning, Read in the evening.
    private func model(over: Bool = false) -> AppModel {
        var read = RoutineTask(name: "Read", symbol: "book.fill", minutes: 20)
        read.profileID = evening.id
        let shower = RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10)
        var data = AppData(tasks: [shower, read])
        data.save(evening)
        if over {
            data.run = RoutineRun(tasks: [shower], cooldown: 0, now: .now.addingTimeInterval(-300))
            data.run?.markDone(shower.id, at: .now.addingTimeInterval(-60))
        }
        return AppModel(data: data, reminders: SampleReminders(), events: SampleEvents())
    }

    @Test func theOneThatIsShownStarts() {
        let model = model()
        #expect(model.todaysTasks.map(\.name) == ["Shower"])
        model.show(evening.id)
        #expect(model.todaysTasks.map(\.name) == ["Read"])
        model.startRoutine()
        #expect(model.run?.routine == evening.id)
        #expect(model.data.routine(evening.id).lastStart != nil && model.data.morning.lastStart == nil)
    }

    /// The result of the morning can still be open when the evening starts from its notification.
    @Test func aResultThatIsStillOpenCounts() throws {
        let model = model(over: true)
        #expect(model.run?.isOver == true)
        model.openNotification("\(NotificationPlan.morningPrefix)\(evening.id.uuidString).4")
        #expect(model.run?.routine == evening.id)
        #expect(model.run?.isOver == false)
        #expect(model.data.routineResult(of: RoutineProfile.mainID, on: .now, calendar: model.calendar)?.isComplete == true)
    }

    @Test func aNotificationStartsItsOwn() {
        let model = model()
        model.show(evening.id)
        model.openNotification("\(NotificationPlan.morningPrefix)4")
        #expect(model.run?.routine == RoutineProfile.mainID)
    }

    /// Someone looked at another one. A shortcut still starts the one that fits.
    @Test func aShortcutStartsTheOneForNow() {
        let model = model()
        model.show(evening.id)
        model.startRoutineForNow()
        #expect(model.run?.routine == RoutineProfile.mainID)
    }

    @Test func afterOneTheNextIsShown() {
        let model = model(over: true)
        model.leaveResult()
        #expect(model.run == nil)
        #expect(model.todaysRoutine.id == evening.id)
        #expect(model.takeLight() == RoutineProfile.mainID, "the light sets off where it was")
        #expect(model.takeLight() == nil)
        #expect(model.detail(of: model.todaysRoutines[0]) == "Done")
    }

    @Test func aNewTaskOnlyJoinsItsOwnRun() {
        let model = model()
        model.startRoutine()
        var tea = RoutineTask(name: "Tea", symbol: "cup.and.saucer.fill", minutes: 5)
        tea.profileID = evening.id
        model.saveTask(tea)
        #expect(model.run?.tasks.map(\.name) == ["Shower"])
        model.saveTask(RoutineTask(name: "Breakfast", symbol: "fork.knife", minutes: 5))
        #expect(model.run?.tasks.map(\.name) == ["Shower", "Breakfast"])
    }

    @Test func trackingShowsTheRoutineOfItsTask() {
        let model = model()
        model.startTrack(of: model.data.tasks[1].id)
        model.openTracking(among: model.todaysTasks)
        #expect(model.todaysRoutine.id == evening.id)
        #expect(model.openTask?.id == model.data.tasks[1].id)
    }
}
