import Foundation
import DawnlineCore

extension TestSupport {
    static func data() -> AppData {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-empty") { return AppData() }
        let calendar = Calendar.current, now = Date.now, today = calendar.startOfDay(for: now)
        var data = AppData(tasks: RoutinePreset.all[1].makeTasks())
        data.setWater(ml: 500, on: now, calendar: calendar)

        var plants = TodoItem(title: "Water the plants", symbol: "leaf.fill", tint: .green, due: today, repeats: .weekly)
        plants.setDone(true, at: now)
        data.todos = [
            TodoItem(title: "Call the dentist", symbol: "phone.fill", tint: .blue, due: calendar.date(bySettingHour: 23, minute: 30, second: 0, of: now), hasTime: true, reminds: true),
            TodoItem(title: "Return the parcel", symbol: "shippingbox.fill", due: today, priority: .medium),
            plants,
            TodoItem(title: "Book the train", symbol: "calendar", tint: .violet, due: calendar.date(byAdding: .day, value: 1, to: today))
        ]
        data.lists = [TodoList(name: "Groceries", symbol: "basket.fill", tint: .green, entries: [
            ListEntry(title: "Oat milk", isDone: true), ListEntry(title: "Eggs", isDone: true), ListEntry(title: "Coffee"), ListEntry(title: "Bananas")
        ])]

        if arguments.contains("-folders") {
            let work = TodoFolder(name: "Work", symbol: "briefcase.fill", tint: .blue)
            let home = TodoFolder(name: "Home", symbol: "house.fill", tint: .green, isOpen: false)
            data.folders = [work, home]
            data.todos = [TodoItem(title: "Send the invoice", symbol: "banknote.fill", tint: .blue, due: today),
                          TodoItem(title: "Prepare slides", symbol: "play.rectangle.on.rectangle.fill", tint: .violet),
                          TodoItem(title: "Fix the lamp", symbol: "lamp.desk.fill", tint: .green), TodoItem(title: "Clean the oven", symbol: "oven.fill", tint: .green)]
            for index in data.todos.indices { data.todos[index].folderID = index < 2 ? work.id : home.id }
            data.lists[0].folderID = home.id
        }
        if arguments.contains("-bin") {
            data.todos += [TodoItem(title: "Old receipt", symbol: "receipt.fill"), TodoItem(title: "Cancel the gym", symbol: "dumbbell.fill", tint: .pink)]
            for (index, item) in data.todos.suffix(2).enumerated() { data.throwAway(item.id, at: calendar.date(byAdding: .day, value: index * 8 - 10, to: now) ?? now) }
        }

        if arguments.contains("-running"), let first = data.tasks.first {
            // Two minutes of water, then 2:41 left of a five minute stretch.
            let begin = now.addingTimeInterval(-259)
            data.run = RoutineRun(tasks: data.tasks, now: begin)
            data.run?.markDone(first.id, at: begin.addingTimeInterval(60))
            data.run?.catchUp(to: now)
        }
        if arguments.contains("-water") { data.run = RoutineRun(tasks: data.tasks, now: now.addingTimeInterval(-36)) }
        // Six seconds left of the first task.
        if arguments.contains("-ending") { data.run = RoutineRun(tasks: data.tasks, now: now.addingTimeInterval(-114)) }
        return data
    }
}

/// Stands in for Apple's Reminders in the interface tests.
actor SampleReminders: ReminderSource {
    private var stored = [
        RemoteReminder(id: "1", listName: "Groceries", title: "Buy milk"), RemoteReminder(id: "2", listName: "Groceries", title: "Buy bread"),
        RemoteReminder(id: "3", listName: "Family", title: "Call grandma", due: .now, priority: .high)
    ]

    func hasAccess() -> Bool { true }
    func askForAccess() -> Bool { true }
    func lists() -> [ReminderListInfo] { [ReminderListInfo(id: "Family", name: "Family"), ReminderListInfo(id: "Groceries", name: "Groceries")] }
    func reminders(hiding lists: Set<String>, known: [String]) -> [RemoteReminder]? { stored.filter { !lists.contains($0.listName) } }

    func apply(_ change: ReminderChange) {
        switch change {
        case .delete(let id): stored.removeAll { $0.id == id }
        case .update(_, let new):
            guard let index = stored.firstIndex(where: { $0.id == new.reminderID }) else { return }
            stored[index].title = new.title
            stored[index].completedAt = new.completedAt
        }
    }
}
