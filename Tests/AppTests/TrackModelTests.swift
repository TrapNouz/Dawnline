import DawnlineCore
import Foundation
import Testing
@testable import Dawnline

@MainActor @Suite struct TrackModelTests {
    private let skincare = RoutineTask(name: "Skincare", symbol: "sink.fill", minutes: 10), shower = RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 8)

    /// Skincare started that many seconds ago.
    private func model(since seconds: Double? = nil, _ edit: (inout AppData) -> Void = { _ in }) -> AppModel {
        var data = AppData(tasks: [skincare, shower])
        data.hasSeenIntro = true
        if let seconds { data.startTrack(of: skincare.id, now: .now.addingTimeInterval(-seconds)) }
        edit(&data)
        return AppModel(data: data, reminders: SampleReminders())
    }

    @Test func fromTheCardsIntoTheRoutine() {
        let model = model()
        model.openTracking(among: model.todaysTasks)
        #expect(model.openTask?.tracks == true && model.openTask?.id == skincare.id && model.openTask?.ids == [skincare.id, shower.id])
        model.startTrack(of: shower.id)
        #expect(model.data.isTracking)
        // The other half of a double tap comes where "Done" is by then.
        model.finishTrack()
        #expect(model.data.isTracking)
    }

    @Test func theAnswerChangesTheRoutine() async throws {
        let model = model(since: 452)
        model.finishTrack()
        #expect(model.data.trackedTask?.id == skincare.id && !model.data.isTracking)
        #expect(model.data.tasks.first?.length == 600)
        try await Task.sleep(for: .seconds(0.5))
        model.answerTrack(uses: true)
        #expect(model.data.track == nil)
        #expect((452...455).contains(model.data.tasks.first?.length ?? 0))
    }

    @Test func itsCardIsThereWhenSomeoneComesBack() async {
        // Its start time is now, and it would start by itself.
        let model = model(since: 100) { data in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: .now)
            data.morning = MorningSettings(minutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0), reminds: true, repeats: true, startsOnOpen: true)
        }
        await model.opened()
        #expect(model.openTask?.tracks == true && model.openTask?.id == skincare.id)
        #expect(!model.isRunning, "nobody starts the routine in the middle of a task")
    }

    @Test func aTapOnItsReminderOpensItsCard() {
        let model = model(since: 1300)
        model.page = .todo
        model.openNotification(NotificationPlan.trackPrefix + "still")
        #expect(model.page == .routine && model.openTask?.id == skincare.id && model.openTask?.tracks == true)
    }

    @Test func aRoutineThatStartsEndsIt() {
        let model = model(since: 452)
        model.openTracking(among: model.todaysTasks)
        model.startRoutine()
        #expect(model.isRunning && model.openTask == nil)
        #expect(model.data.track?.isDone == true, "the question waits until later")
        model.openTracking(among: model.todaysTasks)
        #expect(model.openTask == nil, "one thing at a time")
    }

    @Test func aTaskOfAnotherDayIsAlone() {
        let model = model(since: 60)
        let cards = model.tracking(among: [shower], from: 0)
        #expect(cards?.id == skincare.id && cards?.ids == [skincare.id])
        #expect(AppModel(data: AppData(), reminders: SampleReminders()).tracking(among: [], from: 0) == nil)
    }
}
