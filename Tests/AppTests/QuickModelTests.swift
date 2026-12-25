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
        #expect(model.quick.map(\.id) == [tea.id], "it is still there with its tick")
        #expect(model.openQuick == nil)
        model.finishQuick(tea.id)
        try await Task.sleep(for: .seconds(1.5))
        #expect(model.quick.isEmpty && model.quickDone.isEmpty)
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
