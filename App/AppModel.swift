import SwiftUI
import DawnlineCore

/// The app's one source of truth. Every change goes through `change`, which saves it and updates the reminders.
@MainActor @Observable
final class AppModel {
    enum Page { case routine, todo }

    enum Sheet: Identifiable {
        case newTask, editTask(RoutineTask), routine, newTodo(folder: UUID?), editTodo(TodoItem), editList(TodoList), editFolder(TodoFolder), bin, preset(RoutinePreset), settings
        var id: String {
            switch self {
            case .newTask: "newTask"
            case .editTask(let task): task.id.uuidString
            case .routine: "routine"
            case .newTodo: "newTodo"
            case .editTodo(let item): item.id.uuidString
            case .editList(let list): list.id.uuidString
            case .editFolder(let folder): folder.id.uuidString
            case .bin: "bin"
            case .preset(let preset): preset.id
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
    /// Reminders is switched on here, but iOS does not let the app see them.
    private(set) var remindersBlocked = false
    let trash = Trash()

    let calendar = Calendar.autoupdatingCurrent
    @ObservationIgnored private let file: DataFile?
    @ObservationIgnored private var lastPlan: [PlannedNotification]?
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private let reminders: any ReminderSource
    @ObservationIgnored private var toReminders: [ReminderChange] = []
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var needsSync = false

    private init() {
        if TestSupport.isOn {
            file = nil
            reminders = SampleReminders()
            data = TestSupport.data()
            page = TestSupport.page
            return
        }
        let store = DataFile(url: URL.applicationSupportDirectory.appending(path: "Dawnline/data.json"))
        file = store
        reminders = AppleReminders()
        do {
            data = try store.load() ?? AppData()
        } catch {
            data = AppData()
            problem = "Your saved tasks could not be read, so Dawnline started fresh. The old file was kept."
        }
    }

    // MARK: Changes

    /// `fromReminders` marks what Reminders already knows, so it is not sent back.
    func change(fromReminders: Bool = false, _ edit: (inout AppData) -> Void) {
        var copy = data
        edit(&copy)
        guard copy != data else { return }
        let news = fromReminders ? [] : copy.reminderChanges(since: data)
        data = copy
        save()
        updateNotifications()
        guard !news.isEmpty else { return }
        toReminders += news
        Task { await syncReminders() }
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

    func add(_ preset: RoutinePreset, replacing: Bool) {
        change { $0.add(preset, replacing: replacing) }
        sheet = nil
        page = .routine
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
        guard data.binSettings.takesFinished, !item.isDone, item.repeats == .never, item.reminderID == nil else { return }
        Task {
            // Long enough to see the tick.
            try? await Task.sleep(for: .seconds(0.7))
            if data.todos.contains(where: { $0.id == item.id && $0.isDone }) { throwAway(item.id) }
        }
    }

    /// Puts a to-do or a list in the bin, where it can be brought back.
    func throwAway(_ id: UUID) {
        let start = trash.rows[id]
        withAnimation(.smooth(duration: 0.4)) { change { $0.throwAway(id, at: .now) } }
        if let item = data.bin.first(where: { $0.id == id }) { trash.throwIn(item, from: start) }
    }

    /// From an editor: waits until its sheet is out of the way, so the throw can be seen.
    func throwAwayAfterClosing(_ id: UUID) {
        Task {
            try? await Task.sleep(for: .seconds(0.45))
            throwAway(id)
        }
    }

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

    // MARK: Folders

    func saveFolder(_ folder: TodoFolder) {
        change { data in
            if let index = data.folders.firstIndex(where: { $0.id == folder.id }) { data.folders[index] = folder } else { data.folders.append(folder) }
        }
    }

    func toggleFolder(_ id: UUID) {
        change { data in
            if let index = data.folders.firstIndex(where: { $0.id == id }) { data.folders[index].isOpen.toggle() }
        }
    }

    func removeFolder(_ id: UUID, throwingAwayContents: Bool) {
        let before = Set(data.bin.map(\.id)), places = trash.rows
        change { $0.removeFolder(id, throwingAwayContents: throwingAwayContents, at: .now) }
        // A handful is enough to see where everything went.
        for item in data.bin.filter({ !before.contains($0.id) }).prefix(4) { trash.throwIn(item, from: places[item.id]) }
    }

    // MARK: Reminders

    func setReminders(on: Bool) async {
        guard on else {
            remindersBlocked = false
            withAnimation(.smooth) { change { $0.disconnectReminders() } }
            return
        }
        guard await reminders.askForAccess() else {
            remindersBlocked = true
            return
        }
        remindersBlocked = false
        change { $0.reminders.isOn = true }
        await syncReminders()
    }

    func reminderLists() async -> [ReminderListInfo] { data.reminders.isOn ? await reminders.lists() : [] }

    /// Sends what was changed here first, then takes over what Reminders has.
    func syncReminders() async {
        guard data.reminders.isOn else { return }
        needsSync = true
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        while needsSync {
            needsSync = false
            while !toReminders.isEmpty {
                let next = toReminders.removeFirst()
                do { try await reminders.apply(next) } catch { problem = "Reminders did not take a change: \(error.localizedDescription)" }
            }
            remindersBlocked = !(await reminders.hasAccess())
            guard let remote = await reminders.reminders(hiding: data.reminders.hiddenLists, known: data.linkedReminders) else { return }
            guard data.reminders.isOn else { return }
            // Something changed here meanwhile: send that before listening, or it would be undone.
            if !toReminders.isEmpty { needsSync = true }
            if !needsSync { withAnimation(.smooth) { change(fromReminders: true) { $0.merge(remote) } } }
        }
    }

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
