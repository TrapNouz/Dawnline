import DawnlineCore
import Foundation
import Testing
@testable import Dawnline

/// What is ticked drops into the light, but not before its tick was seen.
@MainActor @Suite struct LightTests {
    private func model(_ data: AppData) -> AppModel { AppModel(data: data, reminders: SampleReminders(), events: SampleEvents()) }

    @Test func aTickedOneWaitsBeforeItGoes() async throws {
        let item = TodoItem(title: "Pay the rent"), model = model(AppData(todos: [item]))
        model.toggle(item)
        #expect(model.data.todos[0].isDone)
        #expect(model.settling[item.id] != nil)
        try await Task.sleep(for: .seconds(1))
        #expect(model.settling.isEmpty)
        model.toggle(model.data.todos[0])
        #expect(model.settling[item.id] != nil, "it goes back the same way")
        try await Task.sleep(for: .seconds(1))
        #expect(model.settling.isEmpty)
        #expect(!model.data.todos[0].isDone)
    }

    /// A tick on the wrong row, taken back at once: nothing goes anywhere, not later either.
    @Test func aSecondTapTakesTheFirstOneBack() async throws {
        let item = TodoItem(title: "Pay the rent"), model = model(AppData(todos: [item]))
        model.toggle(item)
        model.toggle(model.data.todos[0])
        #expect(!model.data.todos[0].isDone)
        #expect(model.settling.isEmpty)
        try await Task.sleep(for: .seconds(0.7))
        #expect(model.settling.isEmpty)
    }

    /// One from an earlier day lies in Done and not in the light, so it has nothing to wait for.
    @Test func oneFromAnEarlierDayGoesBackAtOnce() {
        var item = TodoItem(title: "Pay the rent")
        item.setDone(true, at: .now.addingTimeInterval(-2 * 86_400))
        let model = model(AppData(todos: [item]))
        model.toggle(item)
        #expect(!model.data.todos[0].isDone)
        #expect(model.settling.isEmpty)
    }

    @Test func aListGoesWithItsLastTick() {
        let list = TodoList(name: "Groceries", entries: [ListEntry(title: "Milk"), ListEntry(title: "Eggs")])
        var data = AppData()
        data.lists = [list]
        let model = model(data)
        model.toggle(list.entries[0], in: list)
        #expect(model.settling.isEmpty, "one is left")
        model.toggle(list.entries[1], in: model.data.lists[0])
        #expect(model.settling[list.id] != nil)
    }

    @Test func theClassicLookMovesNothing() {
        let item = TodoItem(title: "Pay the rent")
        var data = AppData(todos: [item])
        data.look = .classic
        let model = model(data)
        model.toggle(item)
        #expect(model.data.todos[0].isDone)
        #expect(model.settling.isEmpty)
    }
}
