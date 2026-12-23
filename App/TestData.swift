import Foundation
import DawnlineCore

extension TestSupport {
    static func data() -> AppData {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-empty") { return AppData() }
        let calendar = Calendar.current, now = Date.now, today = calendar.startOfDay(for: now)
        var data = AppData.starter()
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
