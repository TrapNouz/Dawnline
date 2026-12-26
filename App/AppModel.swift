import SwiftUI
import DawnlineCore

/// The app's one source of truth. Every change goes through `change`, which saves it and updates the reminders.
@MainActor @Observable
final class AppModel {
    /// The tabs, from left to right.
    enum Page: Int, CaseIterable { case routine, todo, quick, journey }

    enum Sheet: Identifiable {
        case newTask, editTask(RoutineTask), newRoutine, editRoutine(DayRoutine), profiles, newTodo(folder: UUID?), newList(folder: UUID), editTodo(TodoItem), editList(TodoList, adds: Bool = false), editFolder(TodoFolder), newQuick(name: String?), editQuick(QuickTask), quickHistory, bin, preset(RoutinePreset), pack(OpenedPack), settings, startTime, xp
        var id: String {
            switch self {
            case .newTask: "newTask"
            case .editTask(let task): task.id.uuidString
            case .newRoutine: "newRoutine"
            case .editRoutine(let routine): "routine \(routine.id.uuidString)"
            case .profiles: "profiles"
            case .newTodo(let folder): folder.map { "newTodo \($0)" } ?? "newTodo"
            case .newList(let folder): "newList \(folder)"
            case .editTodo(let item): item.id.uuidString
            case .editList(let list, _): list.id.uuidString
            case .editFolder(let folder): folder.id.uuidString
            // From the plus, or with a name from the page itself.
            case .newQuick(let name): name == nil ? "newQuick" : "newQuick more"
            case .editQuick(let task): task.id.uuidString
            case .quickHistory: "quickHistory"
            case .bin: "bin"
            case .preset(let preset): preset.id
            case .pack(let opened): opened.id.uuidString
            case .settings: "settings"
            case .startTime: "startTime"
            case .xp: "xp"
            }
        }
        /// False for what opens from a menu or from another app: there is no button it could grow out of.
        var hasOrigin: Bool {
            switch self {
            case .profiles, .pack: false
            default: true
            }
        }
    }

    static let shared = AppModel()

    private(set) var data: AppData
    var page: Page = .routine { didSet { if page != oldValue { lastPage = oldValue } } }
    /// Where the current page was opened from.
    private(set) var lastPage: Page = .routine
    var sheet: Sheet? { didSet { followPage() } }
    /// The routine task that is open as a card, over the Routine page.
    var openTask: OpenTask?
    /// The routine someone chose to look at, and when. Without one it is the routine that fits the time.
    private var shownRoutine: (id: UUID, since: Date)?
    /// The routine that was just closed. The light on the line of the day starts from there.
    @ObservationIgnored private var lightFrom: UUID?
    /// A question on the page that waits for an answer.
    var question: Question?
    /// The page that is open, or still on its way back into its button. What it came from stays until then.
    private(set) var openPage: String?
    @ObservationIgnored private var pageTimer: Task<Void, Never>?
    /// Something the person should know, such as a failed save.
    var problem: String?
    /// Notifications are off for the app in iOS Settings.
    private(set) var notificationsBlocked = false
    /// Reminders is switched on here, but iOS does not let the app see them.
    private(set) var remindersBlocked = false
    /// Why the Obsidian vault is not up to date. Nil when all is well.
    private(set) var vaultProblem: VaultError?
    private(set) var lastVaultSync: Date?
    /// What is left of today in Apple's Calendar. Empty while that is switched off.
    private(set) var events: [DayEvent] = []
    /// The first event a routine started now would run into.
    private(set) var clash: DayEvent?
    /// The calendar is switched on here, but iOS does not let the app see it.
    private(set) var eventsBlocked = false
    let trash = Trash()

    let calendar = Calendar.autoupdatingCurrent
    @ObservationIgnored private let file: DataFile?
    @ObservationIgnored private var lastPlan: [PlannedNotification]?
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private let reminders: any ReminderSource
    @ObservationIgnored private var toReminders: [ReminderChange] = []
    @ObservationIgnored private let eventSource: any EventSource
    /// Everything read from Calendar, and the day it was read for.
    @ObservationIgnored private var readEvents: [DayEvent] = []
    @ObservationIgnored private var eventsDay: Date?
    /// What Dawnline's own calendar was last made to hold.
    @ObservationIgnored private var writtenEvents: [OwnEvent]?
    @ObservationIgnored private var isWriting = false
    @ObservationIgnored private var calendarTimer: Task<Void, Never>?
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var needsSync = false
    @ObservationIgnored private var wasSentElsewhere = false
    @ObservationIgnored private let vault = VaultFiles()
    @ObservationIgnored private var vaultTask: Task<Void, Never>?
    @ObservationIgnored private var vaultTimer: Task<Void, Never>?
    /// The data as it was when both notes last matched it.
    @ObservationIgnored private var vaultData: AppData?
    /// The app was opened and has not yet looked whether to start the routine.
    @ObservationIgnored private var isJustOpened = true
    /// iOS does not give out the saved data yet. Nothing is shown or saved until it does.
    private(set) var isLocked = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var needsSave = false
    @ObservationIgnored private var needsPlan = false
    @ObservationIgnored private var plansAll = false
    @ObservationIgnored private var storeTimer: Task<Void, Never>?
    /// When the buttons of the routine last changed places.
    @ObservationIgnored private var lastStep = Date.distantPast
    /// How the to-do page was left, for when it is shown again.
    @ObservationIgnored var todoScroll = 0.0
    /// Where the badge of a finished routine is on the screen. The last sun lands in it.
    @ObservationIgnored var badgeSpot: Spot?
    /// Where the button that starts the routine is, for Ink: it turns into a line there.
    @ObservationIgnored var startFrame: CGRect?
    /// Ticked or unticked a moment ago, and still in their old place. With the dawn look they then go to the light, or back into the night.
    private(set) var settling: [UUID: Date] = [:]
    /// On their way from one side of the line to the other, each as a card of its own.
    private(set) var flying: Set<UUID> = []
    @ObservationIgnored private var settleTimers: [UUID: Task<Void, Never>] = [:]
    /// Any to-do, list or folder at all. Without one the to-do page looks like the others.
    var hasTodos: Bool { !data.todos.isEmpty || !data.lists.isEmpty || !data.folders.isEmpty }
    /// With the dawn look: the end of the to-do page lies in the light, and so does the tab bar.
    var barIsLit = true
    /// Where something on the to-do page just opened, until the page has moved there.
    var opened: CGRect?
    var showsDone = false
    /// Items ticked a moment ago in a list that removes them, and until when they stay.
    @ObservationIgnored private var leaving: [UUID: Date] = [:]
    /// Changes at midnight, so whatever is sorted by day moves by itself while the app is open.
    private(set) var today = Calendar.current.startOfDay(for: .now)
    private(set) var sky = AppModel.skyNow()
    /// The minute it is. Changes while the app is open.
    private(set) var minute = Date(timeIntervalSince1970: (Date.now.timeIntervalSince1970 / 60).rounded(.down) * 60)
    @ObservationIgnored private var skyMinute = 0
    private(set) var dayPart = DayPart(at: TestSupport.skyTime(.current) ?? .now, calendar: .current)
    /// The theme that is shown. It can be another one at night.
    private(set) var look = Look.dawn
    /// It is dark outside, so nothing may glare.
    private(set) var isDark = Sky.isDark(at: TestSupport.skyTime(.current) ?? .now, calendar: .current)

    /// iOS hears nothing of what goes on here: no notifications, and no question whether it may send them.
    @ObservationIgnored private let isSilent: Bool

    private init() {
        isSilent = TestSupport.isSilent
        if TestSupport.isOn {
            file = nil
            reminders = SampleReminders()
            eventSource = SampleEvents()
            data = TestSupport.data()
            page = TestSupport.page
            quick = data.quickTasks(at: .now)
            showLook()
            return
        }
        let store = DataFile(url: URL.applicationSupportDirectory.appending(path: "Dawnline/data.json"))
        file = store
        reminders = AppleReminders()
        eventSource = AppleCalendar()
        do {
            data = try store.load() ?? AppData()
        } catch is DataFile.Locked {
            data = AppData()
            isLocked = true
        } catch {
            data = AppData()
            problem = Self.startedFresh
        }
        // There from the first moment, not only once the clock runs.
        quick = data.quickTasks(at: .now)
        showLook()
    }

    private static let startedFresh = "Your saved tasks could not be read, so Dawnline started fresh. The old file was kept."

    /// iOS can start the app before the phone was unlocked once. The file is there, but closed until then.
    private func unlock() {
        guard isLocked, let file, UIApplication.shared.isProtectedDataAvailable else { return }
        do {
            data = try file.load() ?? AppData()
        } catch {
            if error is DataFile.Locked { try? file.setAside() }
            problem = Self.startedFresh
        }
        isLocked = false
        showLook()
    }

    /// For the app tests: nothing is saved, and nothing of it reaches the person or the next test.
    init(data: AppData, reminders: any ReminderSource, events: any EventSource = AppleCalendar()) {
        isSilent = true
        self.data = data
        self.reminders = reminders
        eventSource = events
        file = nil
        quick = data.quickTasks(at: .now)
        look = data.look(isDark: isDark)
    }

    /// Turns to the theme that fits now.
    private func showLook() {
        look = data.look(isDark: isDark)
        Appearance.shared.show(look, data.inkTone)
    }

    // MARK: Changes

    /// `fromReminders` and `fromVault` mark what the other side already knows, so it is not sent back.
    func change(fromReminders: Bool = false, fromVault: Bool = false, _ edit: (inout AppData) -> Void) {
        unlock()
        guard !isLocked else { return }
        var copy = data
        edit(&copy)
        copy.renewMorning(since: data, at: .now, calendar: calendar)
        guard copy != data else { return }
        copy.earn(since: data, clock: .now, calendar: calendar)
        let news = fromReminders ? [] : copy.reminderChanges(since: data)
        let before = data
        data = copy
        if (copy.look, copy.inkTone, copy.linesAtNight) != (before.look, before.inkTone, before.linesAtNight) { showLook() }
        followSound()
        followIsland()
        save()
        updateNotifications()
        if !fromVault { syncVaultSoon() }
        updateCalendarSoon()
        guard !news.isEmpty else { return }
        toReminders += news
        Task { await syncReminders() }
    }

    private static func skyNow() -> Sky {
        let calendar = Calendar.current, now = TestSupport.skyTime(calendar) ?? .now
        return Sky(at: now, place: Place(of: calendar.timeZone, at: now), calendar: calendar)
    }

    /// Called a few times a second while the app is open.
    func tick() {
        unlock()
        guard !isLocked else { return }
        defer {
            followSound()
            followIsland()
        }
        let now = Date.now
        let day = calendar.startOfDay(for: now)
        if day != today { withAnimation(.smooth) { today = day } }
        let part = DayPart(at: TestSupport.skyTime(calendar) ?? now, calendar: calendar)
        if part != dayPart { withAnimation(.smooth) { dayPart = part } }
        let minute = Int(now.timeIntervalSince1970 / 60)
        if minute != skyMinute {
            skyMinute = minute
            withAnimation(.smooth) { self.minute = Date(timeIntervalSince1970: Double(minute) * 60) }
            let new = Self.skyNow()
            // Back after a while, the sun goes to where it is by now.
            if new != sky { withAnimation(.smooth(duration: 1.2)) { sky = new } }
            let dark = Sky.isDark(at: TestSupport.skyTime(calendar) ?? now, calendar: calendar)
            if dark != isDark { withAnimation(.smooth(duration: 1.2)) { isDark = dark } }
        }
        // Never in the middle of a routine. It waits until that is over.
        if !isRunning, look != data.look(isDark: isDark) { withAnimation(.smooth(duration: 1.2)) { showLook() } }
        showEvents(at: now)
        followQuick(at: now)
        leaving = leaving.filter { $0.value > now }
        if data.hasDoneEntriesToRemove(except: Set(leaving.keys)) {
            withAnimation(.smooth(duration: 0.4)) { change { $0.removeDoneEntries(except: Set(leaving.keys)) } }
        }
        var copy = data
        let hasNews = copy.refresh(now: now, calendar: calendar), hasSeen = copy.sawWakeUp(at: now, calendar: calendar)
        guard copy.answerMorning(at: now, calendar: calendar) || hasNews || hasSeen else { return }
        copy.earn(since: data, clock: .now, calendar: calendar)
        if copy.run?.index != data.run?.index || copy.run?.isResting != data.run?.isResting { lastStep = now }
        withAnimation(.smooth(duration: 0.5)) { data = copy }
        save()
        updateNotifications()
        updateCalendarSoon()
    }

    /// Writes in the background, so a tap never waits for it. What changes meanwhile is written right after.
    private func save() {
        guard let file else { return }
        needsSave = true
        guard saveTask == nil else { return }
        saveTask = Task {
            while needsSave {
                needsSave = false
                let data = data
                let failure = await Task.detached(priority: .userInitiated) { () -> String? in
                    do { try file.save(data) } catch { return error.localizedDescription }
                    return nil
                }.value
                if let failure { problem = "Your latest change could not be saved: \(failure)" }
            }
            saveTask = nil
        }
    }

    /// Asks iOS for a little time to finish something when the app is left.
    private func beforeSleep(_ work: @escaping @MainActor () async -> Void) {
        let time = ExtraTime()
        Task {
            await work()
            time.end()
        }
    }

    // MARK: Routine

    var run: RoutineRun? { data.run }
    /// Of the routine that is shown.
    var todaysTasks: [RoutineTask] {
        _ = today
        return data.tasks(in: todaysRoutine.id, on: .now, calendar: calendar)
    }
    var todaysRoutines: [DayRoutine] {
        _ = today
        return data.routines(on: .now, calendar: calendar)
    }
    /// The one the Routine page shows.
    var todaysRoutine: DayRoutine {
        // Another one can fit the time a minute later.
        _ = minute
        return todaysRoutines.first { $0.id == shownRoutine?.id } ?? data.routineForNow(at: .now, calendar: calendar)
    }
    var hasSeveralRoutines: Bool { data.hasSeveralRoutines(in: todaysProfile.id) }

    func show(_ routine: UUID, after delay: Double = 0) {
        guard todaysRoutine.id != routine else { return shownRoutine = (routine, .now) }
        withAnimation(.smooth(duration: 0.45).delay(delay)) {
            openTask = nil
            shownRoutine = (routine, .now)
        }
    }

    func isDone(_ routine: DayRoutine) -> Bool {
        _ = today
        return data.routineResult(of: routine.id, on: .now, calendar: calendar) != nil
    }

    /// The small words under a routine on the line: when it starts, or how long it takes.
    func detail(of routine: DayRoutine) -> String {
        if isDone(routine) { return "Done" }
        let tasks = data.tasks(in: routine.id, on: .now, calendar: calendar)
        if tasks.isEmpty { return data.tasks(in: routine.id).isEmpty ? "No tasks" : "Not today" }
        return routine.minutes.map(timeText) ?? "\(data.minutes(of: tasks)) min"
    }

    /// "Gym is next, at 5:30 PM." Nil when the day is done, or has only one.
    var nextRoutine: String? {
        _ = today
        return data.routineAfter(todaysRoutine.id, at: .now, calendar: calendar).map { next in
            next.minutes.map { "\(next.name) is next, at \(timeText($0))." } ?? "\(next.name) is next."
        }
    }

    /// Where the light of the line should come from. Only once.
    func takeLight() -> UUID? {
        defer { lightFrom = nil }
        return lightFrom
    }

    func removeRoutine(_ id: UUID) {
        change { $0.removeRoutine(id) }
        shownRoutine = nil
    }

    var todaysProfile: RoutineProfile {
        _ = today
        return data.profile(on: .now, calendar: calendar)
    }

    func useProfile(_ id: UUID) {
        shownRoutine = nil
        change { $0.use(id, now: .now, calendar: calendar) }
    }

    /// "5 tasks, 34 min", of a routine
    func summary(of routine: UUID) -> String {
        let tasks = data.tasks(in: routine)
        return tasks.isEmpty ? "No tasks" : "\(tasks.count) \(tasks.count == 1 ? "task" : "tasks"), \(tasks.reduce(0) { $0 + $1.minutes }) min"
    }

    /// A time of day, from minutes after midnight.
    func timeText(_ minutes: Int) -> String {
        let time = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        return time.formatted(date: .omitted, time: .shortened)
    }

    /// "Mon Tue", in the order this calendar has them.
    func dayNames(_ weekdays: Set<Int>) -> String {
        let first = calendar.firstWeekday
        return weekdays.sorted { ($0 - first + 7) % 7 < ($1 - first + 7) % 7 }.map { calendar.shortWeekdaySymbols[$0 - 1] }.joined(separator: " ")
    }

    /// The app came to the front. Around the start time this starts the routine, if that is switched on.
    func opened() async {
        // A phone call can take the microphone away, and only an app on the screen gets it back.
        ear?.start()
        guard isJustOpened else { return }
        // Back after a while, it is the one that fits the time again.
        if let shown = shownRoutine, abs(shown.since.timeIntervalSinceNow) > 600 { withAnimation(.smooth(duration: 0.45)) { shownRoutine = nil } }
        // The result of one routine must not stand in the way of the next.
        if hasSeveralRoutines, let ended = run?.endedAt, abs(ended.timeIntervalSinceNow) > 600 { withAnimation(.smooth(duration: 0.5)) { closeRun() } }
        island?.tryAgain()
        isJustOpened = false
        // A tapped notification or link arrives right after opening, and may want something else.
        try? await Task.sleep(for: .milliseconds(300))
        guard data.hasSeenIntro, sheet == nil, openTask == nil, !wasSentElsewhere else { return }
        // Someone is in the middle of a task, and comes back to say that it is done.
        if data.isTracking {
            if page == .routine { openTracking(among: todaysTasks) }
            return
        }
        guard data.startsOnOpening(at: .now, calendar: calendar) else { return }
        withAnimation(.smooth) { startRoutineForNow() }
    }

    /// The app is no longer on the screen.
    func closed() {
        isJustOpened = true
        wasSentElsewhere = false
        if saveTask != nil || syncTask != nil {
            beforeSleep {
                await self.saveTask?.value
                await self.syncTask?.value
            }
        }
        finishVault()
        finishCalendar()
    }

    /// From a link in Calendar or a notification.
    func open(_ place: Page) {
        wasSentElsewhere = place != .routine
        sheet = nil
        openTask = nil
        withAnimation(.smooth(duration: 0.4)) { page = place }
    }

    private func followPage() {
        pageTimer?.cancel()
        if let sheet { return openPage = sheet.id }
        pageTimer = Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { withAnimation(.smooth(duration: 0.4)) { openPage = nil } }
        }
    }

    /// The open page, if it is of this kind: one that grows out of its button, or a sheet.
    func sheet(growing: Bool, reduceMotion: Bool) -> Sheet? { sheet.flatMap { ($0.hasOrigin && !reduceMotion) == growing ? $0 : nil } }

    /// iOS says so only when a page is all the way gone. By then a page of the other kind can be open, such as a pack that just arrived, and has to stay.
    func sheetClosed(growing: Bool, reduceMotion: Bool) {
        if sheet(growing: growing, reduceMotion: reduceMotion) != nil { sheet = nil }
    }

    /// Someone opened a pack, here or in another app. Only shows it.
    func openPack(_ url: URL) {
        wasSentElsewhere = true
        Task {
            let opened = OpenedPack(result: await PackFile.read(url))
            // A page that fills the screen has to be gone before a sheet can come up.
            if sheet?.hasOrigin == true {
                sheet = nil
                try? await Task.sleep(for: .milliseconds(700))
            }
            openTask = nil
            sheet = .pack(opened)
        }
    }

    func add(_ pack: Pack, routines: Set<Int>, to target: PackTarget) {
        withAnimation(Motion.behindSheet) { change { $0.add(pack, routines: routines, to: target) } }
        // Ends where the new tasks are.
        if case .tasks(let routine, _) = target, todaysRoutines.contains(where: { $0.id == routine }) {
            sheet = nil
            show(routine, after: 0.4)
            withAnimation(Motion.behindSheet) { page = .routine }
        } else if case .newRoutines = target {
            sheet = nil
            if let new = data.moreRoutines.last { show(new.id, after: 0.4) }
            withAnimation(Motion.behindSheet) { page = .routine }
        } else {
            sheet = data.hasSeenIntro ? .profiles : nil
        }
    }

    /// Nil leaves everything as it was.
    func finishIntro(with morning: MorningSettings?) {
        change {
            if let morning { $0.morning = morning }
            $0.hasSeenIntro = true
        }
        if morning != nil { Task { await askForNotifications() } }
    }

    /// The one that fits the time, for a shortcut that starts it.
    func startRoutineForNow() {
        if run?.isOver ?? true { shownRoutine = nil }
        startRoutine()
    }

    /// Starts the routine that is shown, unless one is already going.
    func startRoutine() {
        if page != .routine { withAnimation(.smooth(duration: 0.4)) { page = .routine } }
        sheet = nil
        if let run {
            guard run.isOver else { return }
            // Its result page is still open. What was done counts, before another one takes its place.
            let shown = shownRoutine
            closeRun()
            shownRoutine = shown
        }
        let tasks = todaysTasks, routine = todaysRoutine.id
        guard !tasks.isEmpty else { return }
        lastStep = .now
        withAnimation(.smooth(duration: 0.5)) {
            openTask = nil
            change {
                // The question about a time that was still running waits until later.
                $0.finishTrack(now: .now)
                $0.run = RoutineRun(tasks: tasks, cooldown: $0.running.cooldown, now: .now)
                $0.noteStart(of: routine, at: TestSupport.skyTime(calendar) ?? .now)
            }
        }
        Task { await askForNotifications() }
    }

    /// The next button comes where the last one was, so the second half of a double tap must not count as a tap on that one.
    private func step(_ edit: (inout AppData) -> Void) {
        // A clock that was set back must not lock the buttons.
        guard abs(lastStep.timeIntervalSinceNow) > 0.35 else { return }
        lastStep = .now
        change(edit)
    }

    func finish(_ id: UUID) { step { $0.run?.markDone(id, at: .now) } }
    func startNext(after id: UUID) { step { $0.run?.startNext(after: id, at: .now) } }
    func addMinute(to id: UUID) { change { $0.run?.addMinute(to: id, at: .now) } }
    func pauseRun() { step { $0.run?.pause(at: .now) } }
    func resumeRun() { step { $0.run?.resume(at: .now) } }
    func closeRun() {
        lightFrom = run?.routine
        shownRoutine = nil
        change { $0.closeRun(at: .now, calendar: calendar) }
    }

    /// The result comes where the buttons of the last task were. Nobody has read it within a second, so a tap that early was still meant for "Done".
    func leaveResult(startsAgain: Bool = false) {
        guard let run, let ended = run.endedAt, abs(ended.timeIntervalSinceNow) > 1 else { return }
        closeRun()
        guard startsAgain else { return }
        shownRoutine = (run.routine, .now)
        startRoutine()
    }

    /// A tap on a task: its card, with the others beside it, or one plain page. The person chooses that in Settings.
    func open(_ task: RoutineTask, among tasks: [RoutineTask], from y: CGFloat) {
        switch data.editStyle {
        case .cards: withAnimation(TaskDeckLayer.opening) { openTask = OpenTask(id: task.id, ids: tasks.map(\.id), y: y) }
        case .page: sheet = .editTask(task)
        }
    }

    func saveTask(_ task: RoutineTask) {
        withAnimation(Motion.behindSheet) {
            change { data in
                if let index = data.tasks.firstIndex(where: { $0.id == task.id }) {
                    let line = data.tasks[index].vaultID
                    data.tasks[index] = task
                    data.tasks[index].vaultID = line
                    // The way it goes on also counts for a routine that is running, like a cooldown chosen in the list.
                    if let cooldown = task.cooldown { data.setCooldown(cooldown, after: task.id) }
                } else {
                    data.tasks.append(task)
                    if let run = data.run, data.tasks(in: run.routine, on: .now, calendar: calendar).contains(where: { $0.id == task.id }) { data.run?.append(task) }
                }
            }
        }
    }

    func add(_ preset: RoutinePreset, replacing: Bool) {
        sheet = nil
        withAnimation(Motion.behindSheet) {
            change { $0.add(preset, replacing: replacing, to: todaysRoutine.id) }
            page = .routine
        }
    }

    /// From its editor: waits until the page is back in the task's row, so the row can be seen going.
    func deleteTaskAfterClosing(_ id: UUID) {
        Task {
            try? await Task.sleep(for: .seconds(0.45))
            withAnimation(.smooth(duration: 0.4)) { change { $0.tasks.removeAll { $0.id == id } } }
        }
    }

    // MARK: Journey

    /// Level 50 is there and was not celebrated yet. That waits until nothing else is going on.
    var showsDawn: Bool { data.journey.level >= Journey.topLevel && !data.journey.sawDawn && data.hasSeenIntro && sheet == nil && openTask == nil && openPage == nil && (run?.isOver ?? true) }

    // MARK: Water

    var routineResult: RoutineResult? {
        _ = today
        return data.routineResult(of: todaysRoutine.id, on: .now, calendar: calendar)
    }
    var waterToday: Int {
        _ = today
        return data.waterML(on: .now, calendar: calendar)
    }
    func setWater(ml: Int) { change { $0.setWater(ml: ml, on: .now, calendar: calendar) } }

    // MARK: To-do

    func saveTodo(_ item: TodoItem) {
        change { $0.save(item) }
        if item.reminds { Task { await askForNotifications() } }
    }

    func toggle(_ item: TodoItem) {
        let goesToBin = data.binSettings.takesFinished && !item.isDone && item.repeats == .never && item.reminderID == nil
        // One that goes to the bin does so from where it is.
        // One that was done on an earlier day lies elsewhere, and goes back from there.
        if !item.isDone || item.completedAt.map({ $0 >= calendar.startOfDay(for: .now) }) ?? false { settle(item.id, from: item.completedAt, for: goesToBin ? 1.3 : 0.42) }
        change { data in
            guard let index = data.todos.firstIndex(where: { $0.id == item.id }) else { return }
            data.todos[index].setDone(!item.isDone, at: .now)
        }
        guard goesToBin else { return }
        Task {
            // Long enough to see the tick.
            try? await Task.sleep(for: .seconds(0.7))
            if data.todos.contains(where: { $0.id == item.id && $0.isDone }) { throwAway(item.id) }
        }
    }

    /// Keeps a row where it is until its tick was seen. A second tap in the meantime takes the first one back, so then it just stays.
    /// `done` is when it was ticked before, which gives it its place in the light.
    private func settle(_ id: UUID, from done: Date? = nil, for seconds: Double) {
        guard look == .dawn else { return }
        settleTimers[id]?.cancel()
        guard settling[id] == nil else {
            settling[id] = nil
            settleTimers[id] = nil
            return
        }
        settling[id] = done ?? .now
        settleTimers[id] = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            settleTimers[id] = nil
            withAnimation(Motion.drop) {
                settling[id] = nil
                flying.insert(id)
            }
            try? await Task.sleep(for: .seconds(0.45))
            withAnimation(.smooth(duration: 0.25)) { _ = flying.remove(id) }
        }
    }

    /// Puts a to-do or a list into a folder, or takes it out of all of them.
    func move(_ id: UUID, to folder: UUID?) { withAnimation(.smooth(duration: 0.45)) { change { $0.move(id, to: folder) } } }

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

    func saveList(_ list: TodoList) { change { $0.save(list) } }

    func toggle(_ entry: ListEntry, in list: TodoList) {
        // The last tick of a list takes all of it along, and the first one that is taken back brings it back.
        let left = list.entries.count { !$0.isDone }
        if entry.isDone ? left == 0 : left == 1, !list.removesDone { settle(list.id, for: 0.55) }
        change { data in
            guard let l = data.lists.firstIndex(where: { $0.id == list.id }),
                  let e = data.lists[l].entries.firstIndex(where: { $0.id == entry.id }) else { return }
            data.lists[l].entries[e].isDone.toggle()
            // Long enough to take back a tick on the wrong one.
            if data.lists[l].removesDone { leaving[entry.id] = .now.addingTimeInterval(2) }
        }
    }

    // MARK: Dynamic Island and Lock Screen

    /// Only the app itself has one, no test and no preview.
    var island: IslandKeeper?

    private func followIsland() { island?.show(data.island(at: .now, calendar: calendar)) }

    /// A button in the Dynamic Island or on the Lock Screen. The app was only woken for this, so what follows from it has to be done before iOS puts it to sleep again.
    func press(_ button: IslandButton, on subject: UUID?) async {
        let time = ExtraTime()
        tick()
        change { $0.press(button, on: subject, at: .now) }
        followQuick()
        await saveTask?.value
        await syncTask?.value
        await island?.settle()
        time.end()
    }

    // MARK: Taking the time of a task

    /// The cards to take the time of one of these tasks. One that is already on its way comes first, and alone if it is none of these.
    func tracking(among tasks: [RoutineTask], from y: CGFloat) -> OpenTask? {
        let tracked = data.trackedTask?.id, ids = tasks.map(\.id)
        guard let first = tracked ?? ids.first else { return nil }
        return OpenTask(id: first, ids: ids.contains(first) ? ids : [first], y: y, tracks: true)
    }

    func openTracking(among tasks: [RoutineTask], from y: CGFloat = 400) {
        guard !isRunning else { return }
        // Its card lies among those of its own routine.
        if let task = data.trackedTask, let routine = todaysRoutines.first(where: { $0.id == task.profileID ?? RoutineProfile.mainID }), routine.id != todaysRoutine.id {
            show(routine.id)
            return withAnimation(TaskDeckLayer.opening) { openTask = tracking(among: todaysTasks, from: y) }
        }
        withAnimation(TaskDeckLayer.opening) { openTask = tracking(among: tasks, from: y) }
    }

    func startTrack(of id: UUID, since start: Date = .now) { track { $0.startTrack(of: id, now: start) } }
    func finishTrack() { track { $0.finishTrack(now: .now) } }
    func answerTrack(uses: Bool) { track { $0.answerTrack(uses: uses, now: .now) } }
    private func track(_ edit: @escaping (inout AppData) -> Void) { withAnimation(.smooth(duration: 0.4)) { step(edit) } }

    // MARK: Quick tasks

    /// Those in sight, the one that ends first on top. Follows the clock.
    private(set) var quick: [QuickTask] = []
    /// Those with a tick. It stays on them until they are out of sight.
    private(set) var quickDone: Set<UUID> = []
    /// Ticked a moment ago, and still in their place.
    @ObservationIgnored private var quickLeaving: [QuickTask] = []
    @ObservationIgnored private var lastQuickStart = Date.distantPast
    /// The one that shows its buttons.
    var openQuick: UUID?

    private func followQuick(at now: Date = .now) {
        let new = (data.quickTasks(at: now) + quickLeaving).sorted(by: QuickTask.inOrder)
        if new != quick { withAnimation(.smooth(duration: 0.3)) { quick = new } }
    }

    /// The second half of a double tap must not start another one.
    func startQuick(name: String, minutes: Int) {
        guard abs(lastQuickStart.timeIntervalSinceNow) > 0.6 else { return }
        lastQuickStart = .now
        saveQuick(QuickTask(name: name, minutes: minutes, now: .now))
    }

    func saveQuick(_ task: QuickTask) {
        change { $0.save(task) }
        followQuick()
        Task { await askForNotifications() }
    }

    func extendQuick(_ id: UUID, byMinutes minutes: Int) {
        change { $0.extendQuick(id, byMinutes: minutes, now: .now) }
        followQuick()
    }

    func finishQuick(_ id: UUID) {
        guard let task = data.quick.first(where: { $0.id == id }) else { return }
        quickDone.insert(id)
        quickLeaving.append(task)
        if openQuick == id { withAnimation(.smooth(duration: 0.25)) { openQuick = nil } }
        change { $0.finishQuick(id, now: .now) }
        Task {
            // Just long enough to see the tick. Anyone who has to wait for more thinks that the tap did not count.
            try? await Task.sleep(for: .seconds(0.18))
            quickLeaving.removeAll { $0.id == id }
            followQuick()
            // It leaves with its tick on.
            try? await Task.sleep(for: .seconds(1))
            quickDone.remove(id)
        }
    }

    func removeQuick(_ id: UUID) {
        change { $0.removeQuick(id) }
        followQuick()
    }

    /// What is over, day by day. It also follows the list on the page: what leaves that comes in here.
    var quickDays: [QuickDay] {
        _ = quick
        return data.quickDays(at: .now, calendar: calendar)
    }

    /// The same one from the history, from now on.
    func startAgain(_ record: QuickRecord) {
        withAnimation(Motion.behindSheet) { saveQuick(QuickTask(name: record.name, symbol: record.symbol, minutes: record.minutes, now: .now)) }
        sheet = nil
    }

    /// A button under its notification. The app was only woken for this, so what follows from it has to be done before iOS puts it to sleep again.
    func answerQuick(_ id: UUID, wantsMore: Bool) async {
        let time = ExtraTime()
        change { data in
            if wantsMore { data.extendQuick(id, byMinutes: 5, now: .now) } else { data.finishQuick(id, now: .now) }
        }
        followQuick()
        await saveTask?.value
        await syncTask?.value
        time.end()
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

    func toggleList(_ id: UUID) {
        change { data in
            if let index = data.lists.firstIndex(where: { $0.id == id }) { data.lists[index].isOpen.toggle() }
        }
    }

    /// The Upcoming in a folder, or the one on the page.
    func toggleUpcoming(in folder: UUID?) {
        change { data in
            if let index = data.folders.firstIndex(where: { $0.id == folder }) { data.folders[index].opensUpcoming.toggle() } else { data.todoView.opensUpcoming.toggle() }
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

    enum OpenReminders {
        case blocked, failed, found([RemoteReminder])
    }

    /// Everything in Reminders that could be copied.
    func openReminders() async -> OpenReminders {
        guard await reminders.askForAccess() else { return .blocked }
        await sendToReminders()
        guard let all = await reminders.reminders(hiding: [], known: []) else { return .failed }
        return .found(data.newToCopy(all))
    }

    /// Copies the open reminders of these lists, as they are right now. Nil when Reminders can't be read.
    func copyReminders(from lists: Set<String>) async -> [RemoteReminder]? {
        await sendToReminders()
        guard let all = await reminders.reminders(hiding: [], known: data.linkedReminders) else { return nil }
        var copied: [RemoteReminder] = []
        withAnimation(.smooth) { change(fromReminders: true) { copied = $0.copyReminders(all.filter { lists.contains($0.listID) }) } }
        if copied.contains(where: \.reminds) { Task { await askForNotifications() } }
        return copied
    }

    /// Changes made here that are still on their way must arrive first, or copying would undo them.
    private func sendToReminders() async {
        await syncReminders()
        while isSyncing { try? await Task.sleep(for: .milliseconds(50)) }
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

    // MARK: Calendar

    /// Something changed in Calendar or Reminders. iCloud can say so many times in a row.
    func storeChanged() {
        storeTimer?.cancel()
        storeTimer = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            Task { await syncReminders() }
            Task { await refreshCalendar() }
        }
    }

    /// The calendar on this iPhone changed, or the app came to the front.
    func refreshCalendar() async {
        await updateCalendar(evenIfSame: true)
        await loadEvents()
    }

    func setEvents(on: Bool) async {
        if on {
            guard await eventSource.askForAccess() else {
                eventsBlocked = true
                return
            }
        }
        change { $0.events.isOn = on }
        await loadEvents()
    }

    func calendarList() async -> [CalendarInfo] {
        data.events.isOn ? await eventSource.calendars().filter { $0.id != data.events.ownCalendar } : []
    }

    func setAddsTasks(_ on: Bool) async { await setAdds(todos: on, routine: on) }

    /// What goes into Dawnline's own calendar. With neither, the calendar goes too.
    func setAdds(todos: Bool, routine: Bool) async {
        if todos || routine {
            guard await eventSource.askForAccess() else {
                eventsBlocked = true
                return
            }
            change { ($0.events.addsTodos, $0.events.addsRoutine) = (todos, routine) }
            await updateCalendar(evenIfSame: true)
        } else {
            let own = data.events.ownCalendar
            change {
                $0.events.stopAdding()
                $0.events.ownCalendar = nil
            }
            // One that is still being written would put the events back.
            while isWriting { try? await Task.sleep(for: .milliseconds(50)) }
            guard let own, !data.events.addsTasks else { return }
            do { try await eventSource.removeOwn(own, within: calendarDays) } catch {
                problem = "Your tasks could not be taken out of Calendar: \(error.localizedDescription)"
            }
        }
        await loadEvents()
    }

    /// The days Dawnline looks after in its own calendar.
    private var calendarDays: DateInterval {
        let today = calendar.startOfDay(for: .now)
        return DateInterval(start: today.addingTimeInterval(-365 * 86_400), end: today.addingTimeInterval(730 * 86_400))
    }

    private func updateCalendarSoon() {
        guard data.events.addsTasks else { return }
        calendarTimer?.cancel()
        calendarTimer = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { await updateCalendar() }
        }
    }

    /// Puts to-dos and mornings into Dawnline's own calendar. Only one runs at a time.
    func updateCalendar(evenIfSame: Bool = false) async {
        if evenIfSame { writtenEvents = nil }
        guard !isWriting else { return }
        isWriting = true
        defer { isWriting = false }
        // Again when something changed meanwhile.
        while data.events.addsTasks {
            let days = calendarDays
            let events = data.eventsForCalendar(now: .now, calendar: calendar, within: days)
            guard events != writtenEvents else { return }
            guard await eventSource.hasAccess() else {
                eventsBlocked = true
                return
            }
            do {
                let old = data.events.ownCalendar
                writtenEvents = events
                let own = try await eventSource.write(events, to: old, within: days)
                guard data.events.addsTasks else {
                    // Switched off meanwhile, before the new calendar was known.
                    if old == nil, let own { try await eventSource.removeOwn(own, within: days) }
                    return
                }
                change {
                    $0.events.ownCalendar = own
                    // Deleting the calendar is a clear no.
                    if own == nil { $0.events.stopAdding() }
                }
            } catch {
                writtenEvents = nil
                if data.events.ownCalendar == nil { change { $0.events.stopAdding() } }
                problem = "Your tasks could not be added to Calendar: \(error.localizedDescription)"
                return
            }
        }
    }

    func loadEvents() async {
        let settings = data.events, today = calendar.startOfDay(for: .now)
        var found: [DayEvent] = []
        eventsBlocked = settings.isOn || settings.addsTasks ? !(await eventSource.hasAccess()) : false
        if settings.isOn {
            let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
            found = await eventSource.events(in: DateInterval(start: today, end: end), hiding: settings.hiddenCalendars.union([settings.ownCalendar].compactMap(\.self)))
            // Switched off or changed meanwhile: that change loads them itself.
            guard data.events == settings else { return }
        }
        eventsDay = today
        readEvents = found
        showEvents(at: .now)
    }

    /// Events that are over leave by themselves, and a new day brings its own.
    private func showEvents(at now: Date) {
        guard data.events.isOn || !events.isEmpty else { return }
        let left = data.events.isOn ? readEvents.left(at: now, calendar: calendar) : []
        if left != events { withAnimation(.smooth) { events = left } }
        let next = left.firstClash(startingAt: now, minutes: data.minutes(of: todaysTasks))
        if next != clash { withAnimation(.smooth) { clash = next } }
        if let eventsDay, eventsDay != calendar.startOfDay(for: now) {
            self.eventsDay = nil
            Task { await loadEvents() }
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
                    let calendar = calendar
                    // Takes a moment with many to-dos, so not while the screen waits.
                    let (new, merged) = await Task.detached(priority: .userInitiated) {
                        var merged = before
                        let new = VaultSync.merge(notes, into: &merged, now: .now, calendar: calendar)
                        return (new, merged)
                    }.value
                    guard data.vault?.id == link.id else { return }
                    guard try await vault.write(new, replacing: notes, in: found.link) else { continue }
                    guard data.vault?.id == link.id else { return }
                    guard data == before else {
                        change(fromVault: true) { $0.takeVaultLines(from: merged) }
                        continue
                    }
                    withAnimation(.smooth) { change(fromVault: true) { $0 = merged } }
                    vaultData = data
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

    /// When the app is left: writes the latest changes before iOS puts it to sleep.
    func finishCalendar() {
        guard data.events.addsTasks else { return }
        beforeSleep { await self.updateCalendar() }
    }

    /// The same for the vault.
    func finishVault() {
        guard data.vault != nil, data != vaultData else { return }
        beforeSleep { await self.syncVault() }
    }

    // MARK: Hands-free

    /// What is heard of a hands-free task. Nil while nothing is listened for.
    struct Heard: Equatable {
        let sign: SoundSign
        let stage: HandsFree.Stage
    }
    private(set) var heard: Heard?
    /// The microphone is off for the app in iOS Settings.
    private(set) var isDeaf = Microphone.isBlocked
    @ObservationIgnored private var handsFree: HandsFree?
    @ObservationIgnored private var ear: (any Ear)?

    @ObservationIgnored private var asksForMicrophone = false

    func askForMicrophone() async {
        guard !TestSupport.isOn, !asksForMicrophone else { return }
        asksForMicrophone = true
        let isAllowed = await Microphone.ask()
        asksForMicrophone = false
        withAnimation(.smooth) { isDeaf = !isAllowed }
        followSound()
    }

    /// Listens while a task runs that someone made hands-free, and in the cooldown right before it. Not a moment longer.
    private func followSound() {
        // The switch can come along to a new iPhone from a backup. What was allowed on the old one does not.
        if run?.toHear != nil, Microphone.isUnasked, UIApplication.shared.applicationState == .active { Task { await askForMicrophone() } }
        let wanted = TestSupport.isOn || Microphone.isAllowed ? run?.toHear : nil, before = handsFree, wasOpen = ear != nil
        if wanted?.task.id != handsFree?.task || wanted?.task.soundSign != handsFree?.sign {
            handsFree = wanted.flatMap { HandsFree($0.task, isNow: $0.isNow, pace: TestSupport.isOn ? SampleEar.pace : nil) }
        } else if wanted?.isNow == true {
            handsFree?.begin()
        }
        // While the routine is paused nobody listens, but what was heard before still counts after that.
        let listens = handsFree != nil && run?.isPaused == false
        guard handsFree != before || listens != wasOpen else { return }
        if listens, !wasOpen {
            handsFree?.goOn()
            let report: @MainActor @Sendable (Sounds) -> Void = { [weak self] in self?.hear($0) }
            ear = TestSupport.isOn ? SampleEar(after: wanted?.isNow == false ? run?.remaining(at: .now) ?? 0 : 0, report: report) : Microphone(report: report)
            ear?.start()
        } else if !listens {
            ear?.stop()
            ear = nil
        }
        withAnimation(.smooth(duration: 0.4)) { heard = listens ? handsFree.map { Heard(sign: $0.sign, stage: $0.stage) } : nil }
        // What they say about the next task depends on whether anybody listens when it starts.
        updateNotifications()
    }

    /// For the notifications: whether this app will be awake to hear a task.
    private var hearing: NotificationPlan.Hearing {
        guard Microphone.isAllowed else { return .never }
        return if ear != nil, let handsFree { .ready(handsFree.task) } else { .asleep }
    }

    private func hear(_ sounds: Sounds) {
        // With the screen off, nobody else moves the routine on.
        tick()
        // A last report can still be on its way when nobody listens any more.
        guard ear != nil, var sound = handsFree else { return }
        let isDone = sound.hear(sounds, at: .now)
        handsFree = sound
        let new = Heard(sign: sound.sign, stage: sound.stage)
        if new != heard { withAnimation(.smooth(duration: 0.4)) { heard = new } }
        guard isDone else { return }
        withAnimation(.smooth(duration: 0.5)) { finish(sound.task) }
        guard let notice = data.heardNotice(for: sound.task, at: .now), !isSilent else { return }
        // While the page is on the screen it only makes its sound.
        Task { try? await Notifications.send(notice) }
        // Without the microphone iOS puts the app back to sleep. What comes next has to be planned before that.
        beforeSleep {
            await self.saveTask?.value
            await self.syncTask?.value
        }
    }

    /// Someone is not done yet, although nothing is heard.
    func notYet() {
        handsFree?.notYet()
        if let handsFree { heard = Heard(sign: handsFree.sign, stage: handsFree.stage) }
    }

    // MARK: Getting up

    /// Today's routine is still ahead.
    var waitsForSteps: Bool { data.waitsForSteps(at: .now, calendar: calendar) }

    /// Throws what is in the way of telling someone that they are up.
    func checkWakeUp() async throws {
        unlock()
        guard !isLocked else { throw WakeError.locked }
        guard await Notifications.isAllowed() else { throw WakeError.notificationsOff }
    }

    /// An automation of the Shortcuts app says that someone got up. The app may be asleep, and goes back to sleep right after this.
    func gotUp() async throws {
        try await checkWakeUp()
        var copy = data
        let notice = copy.gotUp(at: .now, calendar: calendar)
        data = copy
        save()
        if let notice { try await Notifications.send(notice) }
        await saveTask?.value
    }

    /// What it looks and sounds like, to try it.
    var upSample: PlannedNotification { data.upSample(at: .now, calendar: calendar) }

    func sendUpSample() async {
        await askForNotifications()
        guard !notificationsBlocked, !isSilent else { return }
        do { try await Notifications.send(upSample) } catch { problem = "The notification could not be sent: \(error.localizedDescription)" }
    }

    // MARK: Notifications

    func askForNotifications() async {
        guard !isSilent else { return }
        setBlocked(!(await Notifications.ask()))
        updateNotifications(force: true)
    }

    /// Called when the app comes to the front: the permission may have changed in Settings.
    func refreshNotifications() async {
        guard !isSilent else { return }
        // Something is waiting to be sent, but on a new iPhone nobody may have been asked yet.
        let isNeeded = data.hasSeenIntro && !NotificationPlan.make(for: data, now: .now, calendar: calendar).isEmpty
        setBlocked(isNeeded ? !(await Notifications.ask()) : await Notifications.isBlocked())
        await Notifications.clearAnswered()
        updateNotifications(force: true)
    }

    private func setBlocked(_ blocked: Bool) {
        if blocked != notificationsBlocked { withAnimation(.smooth) { notificationsBlocked = blocked } }
    }

    /// Plans in the background, one at a time. `force` hands everything to iOS again, not only what is different.
    private func updateNotifications(force: Bool = false) {
        guard !isSilent else { return }
        needsPlan = true
        if force { plansAll = true }
        guard syncTask == nil else { return }
        syncTask = Task {
            while needsPlan {
                needsPlan = false
                let data = data, calendar = calendar, hearing = hearing
                let plan = await Task.detached(priority: .userInitiated) { NotificationPlan.make(for: data, now: .now, calendar: calendar, hearing: hearing) }.value
                // Something changed meanwhile: only the latest counts.
                if needsPlan { continue }
                let old = plansAll ? nil : lastPlan
                plansAll = false
                guard plan != old else { continue }
                lastPlan = plan
                await Notifications.replace(old, with: plan)
            }
            syncTask = nil
        }
    }

    func openNotification(_ id: String) {
        if id.hasPrefix(NotificationPlan.morningPrefix) {
            // The first routine of a profile has no name in it.
            let routine = id == NotificationPlan.upID ? data.routineForGettingUp(on: .now, calendar: calendar).id : NotificationPlan.routine(in: id) ?? todaysProfile.id
            if run?.isOver ?? true { shownRoutine = (routine, .now) }
            startRoutine()
        }
        else if id.hasPrefix(NotificationPlan.runPrefix) { open(.routine) }
        else if id.hasPrefix(NotificationPlan.trackPrefix) {
            open(.routine)
            openTracking(among: todaysTasks)
        }
        else if id.hasPrefix(NotificationPlan.todoPrefix) { open(.todo) }
        else if let task = NotificationPlan.quickTask(in: id) {
            open(.quick)
            openQuick = task
        }
    }
}

/// Time from iOS after the app is left. Given back when the work is done, or when iOS wants it back: keeping it would end the app.
@MainActor
private final class ExtraTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init() {
        id = UIApplication.shared.beginBackgroundTask { [weak self] in MainActor.assumeIsolated { self?.end() } }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
