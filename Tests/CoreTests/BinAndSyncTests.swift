import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()
private let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9))!
private func days(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: now)! }

@Suite struct BinTests {
    private let milk = TodoItem(title: "Buy milk", notes: "Oat", due: now, hasTime: true, reminds: true, repeats: .weekly)
    private let packing = TodoList(name: "Packing", entries: [ListEntry(title: "Socks", isDone: true)])

    @Test func savingSomethingThatIsInTheBinTakesItOut() {
        var data = AppData(todos: [milk], lists: [packing])
        data.throwAway(milk.id, at: now)
        data.throwAway(packing.id, at: now)
        data.save(milk)
        data.save(packing)
        #expect(data.todos == [milk])
        #expect(data.lists == [packing])
        #expect(data.bin.isEmpty)
        var renamed = milk
        renamed.title = "Buy oat milk"
        data.todos[0].vaultID = "abc"
        data.save(renamed)
        #expect(data.todos.map(\.title) == ["Buy oat milk"])
        #expect(data.todos[0].vaultID == "abc")
    }

    @Test func throwingAwayAndRestoringKeepsEverything() {
        var data = AppData(todos: [milk], lists: [packing])
        data.throwAway(milk.id, at: now)
        data.throwAway(packing.id, at: days(1))
        #expect(data.todos.isEmpty)
        #expect(data.lists.isEmpty)
        #expect(data.bin.map(\.title) == ["Packing", "Buy milk"])
        data.restore(milk.id)
        data.restore(packing.id)
        #expect(data.todos == [milk])
        #expect(data.lists == [packing])
        #expect(data.bin.isEmpty)
    }

    @Test func nothingInTheBinRemindsYou() {
        var data = AppData(todos: [milk])
        #expect(!NotificationPlan.make(for: data, now: days(-1), calendar: calendar).isEmpty)
        data.throwAway(milk.id, at: now)
        #expect(NotificationPlan.make(for: data, now: days(-1), calendar: calendar).isEmpty)
    }

    @Test func emptiesItselfAfterTheChosenTime() {
        var data = AppData(todos: [milk])
        data.binSettings.keepDays = 7
        data.throwAway(milk.id, at: now)
        #expect(data.binDeadline(data.bin[0], calendar: calendar) == days(7))
        let early = data.refresh(now: days(7).addingTimeInterval(-1), calendar: calendar)
        #expect(!early)
        #expect(data.bin.count == 1)
        let due = data.refresh(now: days(7), calendar: calendar)
        #expect(due)
        #expect(data.bin.isEmpty)
    }

    @Test func neverMeansNever() {
        var data = AppData(todos: [milk])
        data.binSettings.keepDays = nil
        data.throwAway(milk.id, at: now)
        data.refresh(now: days(4000), calendar: calendar)
        #expect(data.bin.count == 1)
        #expect(data.binDeadline(data.bin[0], calendar: calendar) == nil)
    }

    @Test func aShorterTimeShowsWhatItWouldDelete() {
        var data = AppData(todos: [milk], lists: [packing])
        data.throwAway(milk.id, at: days(-10))
        data.throwAway(packing.id, at: now)
        #expect(data.expired(keepDays: 7, now: now, calendar: calendar).map(\.title) == ["Buy milk"])
        #expect(data.expired(keepDays: 30, now: now, calendar: calendar).isEmpty)
        #expect(data.expired(keepDays: nil, now: now, calendar: calendar).isEmpty)
    }

    @Test func deletingForeverAndEmptying() {
        var data = AppData(todos: [milk], lists: [packing])
        data.throwAway(milk.id, at: now)
        data.throwAway(packing.id, at: now)
        data.deleteForever(milk.id)
        #expect(data.bin.map(\.title) == ["Packing"])
        data.emptyBin()
        data.restore(packing.id)
        #expect(data.lists.isEmpty)
    }

    @Test func theBinAndItsSettingsAreSaved() throws {
        var data = AppData(todos: [milk])
        data.throwAway(milk.id, at: now)
        data.binSettings.keepDays = nil
        data.binSettings.takesFinished = true
        data.reminders.isOn = true
        data.reminders.hiddenLists = ["work"]
        let file = DataFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("dawnline-\(UUID().uuidString).json"))
        try file.save(data)
        #expect(try file.load() == data)
    }
}

@Suite struct ReminderSyncTests {
    private func reminder(_ id: String, _ title: String) -> RemoteReminder { RemoteReminder(id: id, listName: "Home", title: title) }

    @Test func remindersComeInWithAFittingIcon() {
        var data = AppData(todos: [TodoItem(title: "Mine")])
        data.merge([reminder("a", "Clean my clothes"), reminder("b", "Xqzt")])
        #expect(data.todos.map(\.title) == ["Mine", "Clean my clothes", "Xqzt"])
        #expect(data.todos[1].symbol == "washer.fill")
        #expect(data.todos[2].symbol == "bell.fill")
        #expect(data.todos[1].listName == "Home")
    }

    @Test func syncingAgainChangesNothing() {
        var data = AppData()
        let remote = [RemoteReminder(id: "a", listName: "Home", title: "Rent", notes: "x", due: now, hasTime: true, reminds: true, repeats: .monthly, priority: .high)]
        data.merge(remote)
        let once = data
        data.merge(remote)
        #expect(data == once)
        #expect(data.todos[0].due == now)
        #expect(data.todos[0].repeats == .monthly)
        #expect(data.todos[0].priority == .high)
        #expect(data.todos[0].reminds)
    }

    @Test func changesInRemindersArriveAndIconsStay() {
        var data = AppData()
        data.merge([reminder("a", "Call"), reminder("b", "Gone")])
        data.todos[0].symbol = "star.fill"
        data.todos[0].tint = .pink
        let id = data.todos[0].id
        var changed = reminder("a", "Call the bank")
        changed.due = now
        changed.completedAt = now
        data.merge([changed])
        #expect(data.todos.count == 1)
        #expect(data.todos[0].id == id)
        #expect(data.todos[0].title == "Call the bank")
        #expect(data.todos[0].due == now)
        #expect(data.todos[0].isDone)
        #expect(data.todos[0].symbol == "star.fill")
        #expect(data.todos[0].tint == .pink)
    }

    @Test func finishedOnesDoNotComeIn() {
        var done = reminder("a", "Old")
        done.completedAt = now
        var data = AppData()
        data.merge([done])
        #expect(data.todos.isEmpty)
    }

    /// Apple's app rings and repeats these itself.
    @Test func remindersDoNotRingOrRepeatTwice() {
        var data = AppData()
        data.merge([RemoteReminder(id: "a", listName: "Home", title: "Pills", due: days(1), hasTime: true, reminds: true, repeats: .daily)])
        #expect(NotificationPlan.make(for: data, now: now, calendar: calendar).isEmpty)
        data.todos[0].setDone(true, at: now)
        data.refresh(now: days(2), calendar: calendar)
        #expect(data.todos[0].isDone)
    }

    @Test func turningItOffLeavesOnlyYourOwn() {
        var data = AppData(todos: [TodoItem(title: "Mine")])
        data.reminders.isOn = true
        data.merge([reminder("a", "Theirs")])
        data.disconnectReminders()
        #expect(data.todos.map(\.title) == ["Mine"])
        #expect(!data.reminders.isOn)
    }

    @Test func aRestoredReminderIsNotRemovedByTheNextSync() {
        var data = AppData()
        data.merge([reminder("a", "Call")])
        data.throwAway(data.todos[0].id, at: now)
        data.merge([])
        #expect(data.bin.count == 1)
        data.restore(data.bin[0].id)
        data.merge([])
        #expect(data.todos.map(\.title) == ["Call"])
    }
}
