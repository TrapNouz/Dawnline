import EventKit
import Testing
import DawnlineCore
@testable import Dawnline

/// Works on the simulator's own Reminders, in a list made for the test.
@MainActor
@Suite(.serialized) struct RemindersTests {
    private struct NoAccess: Error {}

    /// The build allows the app in before the tests. Without that, iOS would wait for someone to answer its question.
    private func withList(_ name: String, _ test: @MainActor (EKEventStore, EKCalendar, AppleReminders) async throws -> Void) async throws {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { throw NoAccess() }
        let store = EKEventStore()
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = name
        list.source = try #require(store.defaultCalendarForNewReminders()?.source ?? store.sources.first { $0.sourceType == .local })
        try store.saveCalendar(list, commit: true)
        defer { try? store.removeCalendar(list, commit: true) }
        try await test(store, list, AppleReminders())
    }

    private func add(_ title: String, to list: EKCalendar, in store: EKEventStore, _ edit: (EKReminder) -> Void = { _ in }) throws -> String {
        let reminder = EKReminder(eventStore: store)
        reminder.title = title
        reminder.calendar = list
        edit(reminder)
        try store.save(reminder, commit: true)
        return reminder.calendarItemIdentifier
    }

    @Test func readsWhatRemindersHas() async throws {
        try await withList("Dawnline groceries") { store, list, apple in
            let id = try add("Buy milk", to: list, in: store) { reminder in
                reminder.notes = "Oat"
                reminder.priority = 1
                reminder.dueDateComponents = DateComponents(year: 2027, month: 3, day: 4, hour: 8, minute: 30)
                reminder.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)]
            }
            let all = try #require(await apple.reminders(hiding: [], known: []))
            let milk = try #require(all.first { $0.id == id })
            #expect(milk.title == "Buy milk")
            #expect(milk.listName == "Dawnline groceries")
            #expect(milk.notes == "Oat")
            #expect(milk.priority == .high)
            #expect(milk.hasTime)
            #expect(milk.repeats == .weekly)
            #expect(milk.due == Calendar(identifier: .gregorian).date(from: DateComponents(year: 2027, month: 3, day: 4, hour: 8, minute: 30)))
            let lists = await apple.lists()
            #expect(lists.contains { $0.name == "Dawnline groceries" })
            let hidden = try #require(await apple.reminders(hiding: [list.calendarIdentifier], known: [id]))
            #expect(!hidden.contains { $0.id == id })
        }
    }

    /// The model with the real Reminders: the to-dos come in, and nothing changes there.
    @Test func copyingLeavesRemindersAsTheyAre() async throws {
        try await withList("Dawnline copy") { store, list, apple in
            let id = try add("Lamp", to: list, in: store) { reminder in
                reminder.dueDateComponents = DateComponents(year: 2027, month: 3, day: 4)
                reminder.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .weekly, interval: 2, end: nil)]
            }
            let all = try #require(await apple.reminders(hiding: [], known: []))
            let lamp = try #require(all.first { $0.id == id })
            #expect(lamp.extras == [.repeats])
            #expect(lamp.listID == list.calendarIdentifier)
            // Reading the list's identifier inside the closure crashes the compiler of Xcode 27.2.
            let listID = list.calendarIdentifier
            var data = AppData()
            data.copyReminders(all.filter { $0.listID == listID })
            #expect(data.todos.map(\.title) == ["Lamp"])
            let before = data
            data.todos.removeAll()
            #expect(data.reminderChanges(since: before).isEmpty)
            // The store has to stay, or the reminder loses its details.
            let other = EKEventStore()
            let saved = try #require(other.calendarItem(withIdentifier: id) as? EKReminder)
            #expect(saved.title == "Lamp" && saved.recurrenceRules?.first?.interval == 2 && !saved.isCompleted)
        }
    }

    @Test func sendsChangesAndKeepsWhatItDoesNotKnow() async throws {
        try await withList("Dawnline home") { store, list, apple in
            let id = try add("Lamp", to: list, in: store) { reminder in
                reminder.dueDateComponents = DateComponents(year: 2027, month: 3, day: 4)
                reminder.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .weekly, interval: 2, end: nil)]
            }
            var data = AppData()
            data.reminders.isOn = true
            data.merge(try #require(await apple.reminders(hiding: [], known: [])))
            let index = try #require(data.todos.firstIndex { $0.reminderID == id })
            let before = data
            data.todos[index].title = "Fix the lamp"
            data.todos[index].priority = .low
            for change in data.reminderChanges(since: before) { try await apple.apply(change) }

            let other = EKEventStore()
            let saved = try #require(other.calendarItem(withIdentifier: id) as? EKReminder)
            #expect(saved.title == "Fix the lamp")
            #expect(saved.priority == 9)
            #expect(saved.recurrenceRules?.first?.interval == 2, "every two weeks was lost")
            #expect(saved.dueDateComponents?.day == 4)
        }
    }

    @Test func tickingAndDeletingReachReminders() async throws {
        try await withList("Dawnline errands") { store, list, apple in
            let ticked = try add("Stamps", to: list, in: store), deleted = try add("Parcel", to: list, in: store)
            var data = AppData()
            data.reminders.isOn = true
            data.merge(try #require(await apple.reminders(hiding: [], known: [])))
            let before = data
            let stamps = try #require(data.todos.firstIndex { $0.reminderID == ticked })
            data.todos[stamps].setDone(true, at: .now)
            let parcel = try #require(data.todos.first { $0.reminderID == deleted })
            data.throwAway(parcel.id, at: .now)
            for change in data.reminderChanges(since: before) { try await apple.apply(change) }
            let other = EKEventStore()
            #expect((other.calendarItem(withIdentifier: ticked) as? EKReminder)?.isCompleted == true)
            #expect(other.calendarItem(withIdentifier: deleted) == nil)

            data.merge(try #require(await apple.reminders(hiding: [], known: data.linkedReminders)))
            #expect(data.todos.first { $0.reminderID == ticked }?.isDone == true, "a finished one stays, ticked")
            #expect(data.bin.map(\.title) == ["Parcel"])
        }
    }
}
