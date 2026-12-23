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
    /// Why the Obsidian vault is not up to date. Nil when all is well.
    private(set) var vaultProblem: VaultError?
    private(set) var lastVaultSync: Date?
    let trash = Trash()

    let calendar = Calendar.autoupdatingCurrent
    @ObservationIgnored private let file: DataFile?
    @ObservationIgnored private var lastPlan: [PlannedNotification]?
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private let reminders: any ReminderSource
    @ObservationIgnored private var toReminders: [ReminderChange] = []
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var needsSync = false
    @ObservationIgnored private let vault = VaultFiles()
    @ObservationIgnored private var vaultTask: Task<Void, Never>?
    @ObservationIgnored private var vaultTimer: Task<Void, Never>?
    /// The data as it was when both notes last matched it.
    @ObservationIgnored private var vaultData: AppData?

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

    /// For the app tests: nothing is saved.
    init(data: AppData, reminders: any ReminderSource) {
        self.data = data
        self.reminders = reminders
        file = nil
    }

    // MARK: Changes

    /// `fromReminders` and `fromVault` mark what the other side already knows, so it is not sent back.
    func change(fromReminders: Bool = false, fromVault: Bool = false, _ edit: (inout AppData) -> Void) {
        var copy = data
        edit(&copy)
        guard copy != data else { return }
        let news = fromReminders ? [] : copy.reminderChanges(since: data)
        data = copy
        save()
        updateNotifications()
        if !fromVault { syncVaultSoon() }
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
                let line = data.tasks[index].vaultID
                data.tasks[index] = task
                data.tasks[index].vaultID = line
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
            if let index = data.todos.firstIndex(where: { $0.id == item.id }) {
                // It may have got its line in the vault while the editor was open.
                let line = data.todos[index].vaultID
                data.todos[index] = item
                data.todos[index].vaultID = line
            } else {
                data.todos.append(item)
            }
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
            if let index = data.lists.firstIndex(where: { $0.id == list.id }) {
                let line = data.lists[index].vaultID
                data.lists[index] = list
                data.lists[index].vaultID = line
            } else {
                data.lists.append(list)
            }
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

    // MARK: Obsidian

    @discardableResult
    func connectVault(_ folder: URL, evenIfUnsure: Bool = false) async -> VaultFiles.Choice? {
        do {
            let choice = try await vault.examine(folder, evenIfUnsure: evenIfUnsure)
            switch choice {
            case .vault(let link):
                vaultProblem = nil
                lastVaultSync = nil
                change(fromVault: true) { $0.vault = link }
                await syncVault()
            case .several: problem = "There is more than one vault in that folder. Open the one you want, then tap Open."
            case .unsure: break
            }
            return choice
        } catch {
            problem = error.localizedDescription
            return nil
        }
    }

    func disconnectVault() {
        vaultTimer?.cancel()
        vaultProblem = nil
        vaultData = nil
        change(fromVault: true) { $0.vault = nil }
    }

    /// Waits a moment, so a few quick changes are saved in one go.
    private func syncVaultSoon() {
        guard data.vault != nil else { return }
        vaultTimer?.cancel()
        vaultTimer = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { await syncVault() }
        }
    }

    /// Brings the notes in the vault and the data here together. Only one runs at a time.
    func syncVault() async {
        while let running = vaultTask { await running.value }
        guard data.vault != nil else { return }
        let task = Task {
            await mergeVault()
            vaultTask = nil
        }
        vaultTask = task
        await task.value
    }

    private func mergeVault() async {
        // Tried again when either side changed while the notes were being saved.
        for _ in 0..<6 {
            guard let link = data.vault else { return }
            do {
                let found = try await vault.read(link)
                guard data.vault?.id == link.id else { return }
                if (found.link.bookmark, found.link.name, found.link.path) != (link.bookmark, link.name, link.path) {
                    change(fromVault: true) {
                        $0.vault?.bookmark = found.link.bookmark
                        $0.vault?.name = found.link.name
                        $0.vault?.path = found.link.path
                    }
                }
                let notes = found.notes, before = data
                let isSame = notes.tasks == link.lastTasks && notes.routine == link.lastRoutine && notes.otherTasks.isEmpty && notes.otherRoutines.isEmpty
                if !(isSame && before == vaultData) {
                    var merged = before
                    let new = VaultSync.merge(notes, into: &merged, now: .now, calendar: calendar)
                    guard try await vault.write(new, replacing: notes, in: found.link) else { continue }
                    guard data.vault?.id == link.id else { return }
                    guard data == before else {
                        change(fromVault: true) { $0.takeVaultLines(from: merged) }
                        continue
                    }
                    withAnimation(.smooth) { change(fromVault: true) { $0 = merged } }
                    vaultData = merged
                }
                vaultProblem = nil
                lastVaultSync = .now
                return
            } catch {
                guard data.vault?.id == link.id else { return }
                let new = error as? VaultError ?? .unreachable
                // Once is enough. The settings keep showing it.
                if new != .unreachable, new != vaultProblem { problem = new.localizedDescription }
                vaultProblem = new
                return
            }
        }
    }

    /// While the app is open: takes over what Obsidian or iCloud changed meanwhile.
    func watchVault() async {
        while !Task.isCancelled {
            await syncVault()
            try? await Task.sleep(for: .seconds(8))
        }
    }

    /// When the app is left: saves the latest changes before iOS puts it to sleep.
    func finishVault() {
        guard data.vault != nil, data != vaultData else { return }
        let more = UIApplication.shared.beginBackgroundTask()
        Task {
            await syncVault()
            UIApplication.shared.endBackgroundTask(more)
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
