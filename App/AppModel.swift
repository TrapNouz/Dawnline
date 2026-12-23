import SwiftUI
import DawnlineCore

/// The app's one source of truth. Every change goes through `change`, which saves it and updates the reminders.
@MainActor @Observable
final class AppModel {
    enum Page { case routine, todo }

    enum Sheet: Identifiable {
        case newTask, editTask(RoutineTask), routine, newTodo, editTodo(TodoItem), editList(TodoList), settings
        var id: String {
            switch self {
            case .newTask: "newTask"
            case .editTask(let task): task.id.uuidString
            case .routine: "routine"
            case .newTodo: "newTodo"
            case .editTodo(let item): item.id.uuidString
            case .editList(let list): list.id.uuidString
            case .settings: "settings"
            }
        }
    }

    static let shared = AppModel()

    private(set) var data: AppData
    var page: Page = .routine
    var sheet: Sheet?
    /// Something the person should know, such as a failed save.
    var problem: String?
    /// Notifications are off for the app in iOS Settings.
    private(set) var notificationsBlocked = false

    let calendar = Calendar.autoupdatingCurrent
    @ObservationIgnored private let file: DataFile?
    @ObservationIgnored private var lastPlan: [PlannedNotification]?
    @ObservationIgnored private var syncTask: Task<Void, Never>?

    private init() {
        if TestSupport.isOn {
            file = nil
            data = TestSupport.data()
            page = TestSupport.page
            return
        }
        let store = DataFile(url: URL.applicationSupportDirectory.appending(path: "Dawnline/data.json"))
        file = store
        do {
            data = try store.load() ?? .starter()
        } catch {
            data = .starter()
            problem = "Your saved tasks could not be read, so Dawnline started fresh. The old file was kept."
        }
    }

    // MARK: Changes

    func change(_ edit: (inout AppData) -> Void) {
        var copy = data
        edit(&copy)
        guard copy != data else { return }
        data = copy
        save()
        updateNotifications()
    }

    /// Called a few times a second while the app is open.
    func tick() {
        let now = Date.now
        var copy = data
        guard copy.refresh(now: now, calendar: calendar) else { return }
        withAnimation(.smooth(duration: 0.5)) { data = copy }
        save()
        updateNotifications()
    }

    private func save() {
        guard let file else { return }
        do { try file.save(data) } catch { problem = "Your latest change could not be saved: \(error.localizedDescription)" }
    }

    // MARK: Routine

    var run: RoutineRun? { data.run }
    var todaysTasks: [RoutineTask] { data.tasks(on: .now, calendar: calendar) }

    /// Starts today's routine, unless one is already going.
    func startRoutine() {
        page = .routine
        sheet = nil
        if let run, !run.isOver { return }
        let tasks = todaysTasks
        guard !tasks.isEmpty else { return }
        change { $0.run = RoutineRun(tasks: tasks, now: .now) }
        Task { await askForNotifications() }
    }

    func finish(_ id: UUID) { change { $0.run?.markDone(id, at: .now) } }
    func startNext(after id: UUID) { change { $0.run?.startNext(after: id, at: .now) } }
    func addMinute(to id: UUID) { change { $0.run?.addMinute(to: id, at: .now) } }
    func closeRun() { change { $0.run = nil } }

    func saveTask(_ task: RoutineTask) {
        change { data in
            if let index = data.tasks.firstIndex(where: { $0.id == task.id }) {
                data.tasks[index] = task
            } else {
                data.tasks.append(task)
                if task.weekdays.contains(calendar.component(.weekday, from: .now)) { data.run?.append(task) }
            }
        }
    }

    func deleteTask(_ id: UUID) { change { $0.tasks.removeAll { $0.id == id } } }

    // MARK: Water

    var waterToday: Int { data.waterML(on: .now, calendar: calendar) }
    func setWater(ml: Int) { change { $0.setWater(ml: ml, on: .now, calendar: calendar) } }

    // MARK: To-do

    func saveTodo(_ item: TodoItem) {
        change { data in
            if let index = data.todos.firstIndex(where: { $0.id == item.id }) { data.todos[index] = item } else { data.todos.append(item) }
        }
        if item.reminds { Task { await askForNotifications() } }
    }

    func toggle(_ item: TodoItem) {
        change { data in
            guard let index = data.todos.firstIndex(where: { $0.id == item.id }) else { return }
            data.todos[index].setDone(!item.isDone, at: .now)
        }
    }

    func deleteTodo(_ id: UUID) { change { $0.todos.removeAll { $0.id == id } } }

    func saveList(_ list: TodoList) {
        change { data in
            if let index = data.lists.firstIndex(where: { $0.id == list.id }) { data.lists[index] = list } else { data.lists.append(list) }
        }
    }

    func toggle(_ entry: ListEntry, in list: TodoList) {
        change { data in
            guard let l = data.lists.firstIndex(where: { $0.id == list.id }),
                  let e = data.lists[l].entries.firstIndex(where: { $0.id == entry.id }) else { return }
            data.lists[l].entries[e].isDone.toggle()
        }
    }

    func deleteList(_ id: UUID) { change { $0.lists.removeAll { $0.id == id } } }

    // MARK: Notifications

    func askForNotifications() async {
        guard !TestSupport.isOn else { return }
        notificationsBlocked = !(await Notifications.ask())
        updateNotifications(force: true)
    }

    /// Called when the app comes to the front: the permission may have changed in Settings.
    func refreshNotifications() async {
        guard !TestSupport.isOn else { return }
        notificationsBlocked = await Notifications.isBlocked()
        updateNotifications(force: true)
    }

    private func updateNotifications(force: Bool = false) {
        guard !TestSupport.isOn else { return }
        let plan = NotificationPlan.make(for: data, now: .now, calendar: calendar)
        guard force || plan != lastPlan else { return }
        lastPlan = plan
        let previous = syncTask
        syncTask = Task {
            await previous?.value
            guard plan == lastPlan else { return }
            await Notifications.replace(with: plan)
        }
    }

    func openNotification(_ id: String) {
        if id.hasPrefix(NotificationPlan.morningPrefix) { startRoutine() }
        else if id.hasPrefix(NotificationPlan.runPrefix) { sheet = nil; page = .routine }
        else if id.hasPrefix(NotificationPlan.todoPrefix) { sheet = nil; page = .todo }
    }
}
