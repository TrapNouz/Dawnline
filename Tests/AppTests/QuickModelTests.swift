import DawnlineCore
import Foundation
import Testing
@testable import Dawnline

@MainActor @Suite struct QuickModelTests {
    /// Started that many seconds ago, for five minutes.
    private func model(since seconds: Double) -> (AppModel, QuickTask) {
        let tea = QuickTask(name: "Tea", minutes: 5, now: .now.addingTimeInterval(-seconds))
        var data = AppData()
        data.save(tea)
        let model = AppModel(data: data, reminders: SampleReminders())
        model.tick()
        return (model, tea)
    }

    @Test func aTickIsSeenBeforeItGoes() async throws {
        let (model, tea) = model(since: 60)
        #expect(model.quick.map(\.id) == [tea.id])
        model.openQuick = tea.id
        model.finishQuick(tea.id)
        #expect(model.data.quick.isEmpty, "nothing rings for it any more")
        #expect(model.quick.map(\.id) == [tea.id] && model.quickDone == [tea.id], "it is still there with its tick")
        #expect(model.openQuick == nil)
        model.finishQuick(tea.id)
        // The app looks at the clock four times a second. That must not bring it back.
        for _ in 0..<4 {
            model.tick()
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(model.quick.isEmpty, "gone in less than half a second")
        #expect(model.quickDone == [tea.id], "with its tick on, all the way out")
        try await Task.sleep(for: .seconds(1.5))
        #expect(model.quick.isEmpty && model.quickDone.isEmpty)
    }

    @Test func whatWasTickedStartsAgainFromTheHistory() throws {
        let (model, tea) = model(since: 120)
        #expect(model.quickDays.isEmpty)
        model.finishQuick(tea.id)
        let record = try #require(model.quickDays.first?.records.first)
        #expect(record.name == "Tea" && record.isDone && (119...122).contains(record.seconds))
        model.sheet = .quickHistory
        model.startAgain(record)
        #expect(model.sheet == nil)
        let again = try #require(model.data.quick.first)
        #expect(again.name == "Tea" && again.symbol == tea.symbol && again.id != tea.id && abs(again.end.timeIntervalSinceNow - 300) < 5)
        #expect(model.quickDays.first?.records.count == 1, "the one from before stays in the history")
    }

    /// The clock of the app stands still while iOS asks something. What runs is on the page anyway.
    @Test func whatRunsIsThereFromTheFirstMoment() {
        var data = AppData()
        let tea = QuickTask(name: "Tea", minutes: 5, now: .now)
        data.save(tea)
        #expect(AppModel(data: data, reminders: SampleReminders()).quick == [tea])
    }

    @Test func aDoubleTapStartsOnlyOne() async throws {
        let model = AppModel(data: AppData(), reminders: SampleReminders())
        model.startQuick(name: "", minutes: 5)
        model.startQuick(name: "", minutes: 5)
        #expect(model.quick.count == 1)
        try await Task.sleep(for: .seconds(0.8))
        model.startQuick(name: "", minutes: 5)
        #expect(model.quick.count == 2, "someone who wants two can have two")
    }

    @Test func itsReminderBringsMoreTime() async {
        let (model, tea) = model(since: 600)
        #expect(model.quick.isEmpty, "it has left the page long ago")
        await model.answerQuick(tea.id, wantsMore: true)
        #expect(model.quick.map(\.id) == [tea.id])
        #expect(abs((model.quick.first?.end.timeIntervalSinceNow ?? 0) - 300) < 5)
        await model.answerQuick(tea.id, wantsMore: false)
        #expect(model.quick.isEmpty && model.data.quick.isEmpty)
    }

    @Test func aTapOnItsReminderOpensItsPage() {
        let (model, tea) = model(since: 60)
        model.openNotification("\(NotificationPlan.quickPrefix)\(tea.id.uuidString).end")
        #expect(model.page == .quick)
        #expect(model.openQuick == tea.id)
    }

    @Test func itSaysGoodbyeAndIsGone() async throws {
        let (model, tea) = model(since: 299)
        #expect(model.quick.map(\.id) == [tea.id])
        try await Task.sleep(for: .seconds(3))
        model.tick()
        #expect(model.quick.map(\.id) == [tea.id], "a moment to say goodbye")
        try await Task.sleep(for: .seconds(QuickTask.goodbye))
        model.tick()
        #expect(model.quick.isEmpty)
    }
}
