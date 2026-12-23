import Foundation
import Testing
@testable import DawnlineCore

@Suite struct CopyRemindersTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 10))! }
    private func day(_ days: Int, hour: Int = 10) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 22 + days, hour: hour))! }

    private var remote: [RemoteReminder] {
        [
            RemoteReminder(id: "a", listName: "Groceries", title: "Buy milk", notes: "Oat"),
            RemoteReminder(id: "b", listName: "Home", title: "Pay the rent", due: day(1, hour: 18), hasTime: true, reminds: true, repeats: .monthly, priority: .high)
        ]
    }

    @Test func remindersBecomeOwnTodos() throws {
        var data = AppData(todos: [TodoItem(title: "Mine")])
        #expect(data.copyReminders(remote).map(\.id) == ["a", "b"])
        #expect(data.todos.map(\.title) == ["Mine", "Buy milk", "Pay the rent"])
        #expect(data.linkedReminders.isEmpty && !data.reminders.isOn)
        let milk = data.todos[1], rent = data.todos[2]
        #expect(milk.notes == "Oat" && milk.symbol == IconCatalog.match("Buy milk"))
        #expect(rent.due == day(1, hour: 18) && rent.hasTime && rent.reminds && rent.repeats == .monthly && rent.priority == .high)
        #expect(data.folders.map(\.name) == ["Groceries", "Home"])
        #expect(milk.folderID == data.folders[0].id)
    }

    /// While they are connected, Apple's app rings. A copy has to do it by itself.
    @Test func copiesRingAndRepeatByThemselves() {
        var data = AppData()
        data.copyReminders(remote)
        #expect(!NotificationPlan.make(for: data, now: now, calendar: calendar).isEmpty)
        data.todos[1].setDone(true, at: day(1, hour: 19))
        data.refresh(now: day(2), calendar: calendar)
        #expect(!data.todos[1].isDone)
        #expect(data.todos[1].due == calendar.date(byAdding: .month, value: 1, to: day(1, hour: 18)))
    }

    @Test func connectedOnesStayWithTheirLook() {
        var data = AppData()
        data.reminders.isOn = true
        data.merge(remote)
        data.todos[0].symbol = "star.fill"
        data.todos[0].tint = .pink
        let ids = data.todos.map(\.id)
        var newer = remote
        newer[0].title = "Buy oat milk"
        #expect(data.copyReminders(newer).count == 2)
        #expect(data.todos.map(\.id) == ids && data.linkedReminders.isEmpty)
        #expect(data.todos[0].title == "Buy oat milk" && data.todos[0].symbol == "star.fill" && data.todos[0].tint == .pink)
    }

    /// Nothing may be sent to Reminders: there the reminders stay as they are.
    @Test func remindersAreLeftAlone() {
        var data = AppData()
        data.reminders.isOn = true
        data.merge(remote)
        let before = data
        data.copyReminders(remote)
        #expect(data.reminderChanges(since: before).isEmpty)
        let copied = data
        data.throwAway(data.todos[0].id, at: now)
        #expect(data.reminderChanges(since: copied).isEmpty)
    }

    @Test func copyingAgainOnlyBringsWhatIsNew() {
        var data = AppData()
        data.copyReminders(remote)
        // Done and gone for good.
        data.throwAway(data.todos[0].id, at: now)
        data.emptyBin()
        let more = remote + [RemoteReminder(id: "c", listName: "Home", title: "Fix the lamp")]
        #expect(data.newToCopy(more).map(\.id) == ["c"])
        #expect(data.copyReminders(more).map(\.id) == ["c"])
        #expect(data.todos.map(\.title).sorted() == ["Fix the lamp", "Pay the rent"])
        let once = data
        #expect(data.copyReminders(more).isEmpty)
        #expect(data == once)
    }

    @Test func connectingAgainShowsNothingTwice() {
        var data = AppData()
        data.copyReminders(remote)
        data.throwAway(data.todos[0].id, at: now)
        data.reminders.isOn = true
        data.merge(remote)
        #expect(data.todos.map(\.title) == ["Pay the rent"], "one is a to-do already, the other waits in the bin")
        data.disconnectReminders()
        #expect(data.todos.map(\.title) == ["Pay the rent"], "copies stay when the connection goes off")
        #expect(data.folders.contains { $0.name == "Home" })
    }

    /// Copying with the connection on, after some were copied before.
    @Test func copyingWhileConnectedAfterAnEarlierCopy() {
        var data = AppData()
        data.copyReminders([remote[0]])
        data.reminders.isOn = true
        data.merge(remote)
        #expect(data.linkedReminders == ["b"])
        #expect(data.copyReminders(remote).map(\.id) == ["b"])
        #expect(data.todos.map(\.title) == ["Buy milk", "Pay the rent"])
    }

    @Test func listsThatWereNotChosenLeave() {
        var data = AppData()
        data.reminders.isOn = true
        data.merge(remote)
        data.copyReminders(remote.filter { $0.listID == "Home" })
        #expect(data.todos.map(\.title) == ["Pay the rent"])
        #expect(data.folders.map(\.name) == ["Home"])
        #expect(data.newToCopy(remote).map(\.id) == ["a"], "it can still be copied later")
    }

    /// Reminders starts the next one of a repeating reminder itself, and that one is copied too.
    @Test func aFinishedRepeatingOneDoesNotComeBack() {
        var data = AppData()
        data.reminders.isOn = true
        data.merge(remote)
        var done = remote[1]
        done.completedAt = now
        data.copyReminders([done, RemoteReminder(id: "next", listName: "Home", title: "Pay the rent", due: day(32), repeats: .monthly)])
        data.refresh(now: day(3), calendar: calendar)
        #expect(data.todos.count { !$0.isDone } == 1)
    }

    @Test func aFileFromBeforeCopyingStillOpens() throws {
        let old = try JSONDecoder().decode(ReminderSettings.self, from: Data(#"{"isOn":true,"hiddenLists":["work"]}"#.utf8))
        #expect(old.isOn && old.hiddenLists == ["work"] && old.copied.isEmpty)
    }

    @Test func copiesAreSaved() throws {
        var data = AppData()
        data.copyReminders(remote)
        #expect(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data)) == data)
    }
}
