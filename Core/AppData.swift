import Foundation

public struct MorningSettings: Codable, Equatable, Sendable {
    /// Minutes after midnight.
    public var minutes: Int
    /// The routine has a start time, and a notification comes then.
    public var reminds: Bool
    /// The notification keeps coming back until the app is opened.
    public var repeats: Bool
    /// Opening the app in the morning starts the routine by itself.
    public var startsOnOpen: Bool
    /// When the routine was last started, in any way.
    public var lastStart: Date?
    /// When the app was last open at or after the start time.
    public var lastAnswer: Date?
    /// When someone was told today that they are up, see `AppData.gotUp`.
    public var wakeUps: [Date] = []
    /// When they opened the app after that.
    public var sawWakeUp: Date?
    /// When something last said that they got up, whether they were told or not. Shows that it is set up right.
    public var upSignal: Date?

    public init(minutes: Int = 7 * 60, reminds: Bool = false, repeats: Bool = false, startsOnOpen: Bool = false) {
        self.minutes = minutes
        self.reminds = reminds
        self.repeats = repeats
        self.startsOnOpen = startsOnOpen
    }

    /// Written out so that files saved before a value existed still open.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        minutes = try values.decode(Int.self, forKey: .minutes)
        reminds = try values.decode(Bool.self, forKey: .reminds)
        repeats = try values.decodeIfPresent(Bool.self, forKey: .repeats) ?? false
        startsOnOpen = try values.decodeIfPresent(Bool.self, forKey: .startsOnOpen) ?? false
        lastStart = try values.decodeIfPresent(Date.self, forKey: .lastStart)
        lastAnswer = try values.decodeIfPresent(Date.self, forKey: .lastAnswer)
        wakeUps = try values.decodeIfPresent([Date].self, forKey: .wakeUps) ?? []
        sawWakeUp = try values.decodeIfPresent(Date.self, forKey: .sawWakeUp)
        upSignal = try values.decodeIfPresent(Date.self, forKey: .upSignal)
    }
}

extension AppData {
    /// How long before and after the start time opening the app counts as the morning.
    static let early: TimeInterval = 3600, late: TimeInterval = 4 * 3600

    /// When the routine should start on that day. Nil without a start time, or on a day without tasks.
    public func morningStart(on day: Date, calendar: Calendar) -> Date? {
        guard morning.reminds, !tasks(on: day, calendar: calendar).isEmpty else { return nil }
        let minutes = profile(on: day, calendar: calendar).minutes ?? morning.minutes
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
    }

    /// Today's routine was started, or the app was opened after its notification. No more are needed today.
    public func morningIsAnswered(at now: Date, calendar: Calendar) -> Bool {
        [morning.lastStart, morning.lastAnswer].contains { $0.map { calendar.isDate($0, inSameDayAs: now) } ?? false }
    }

    /// The app is open at `now`. Returns true when that answered today's notification.
    @discardableResult
    public mutating func answerMorning(at now: Date, calendar: Calendar) -> Bool {
        guard let start = morningStart(on: now, calendar: calendar), now >= start, !morningIsAnswered(at: now, calendar: calendar) else { return false }
        morning.lastAnswer = now
        return true
    }

    /// A start time that was just moved to later today counts today, even after an earlier one was answered.
    public mutating func renewMorning(since old: AppData, at now: Date, calendar: Calendar) {
        guard run?.isOver ?? true, let start = morningStart(on: now, calendar: calendar), start > now,
              start != old.morningStart(on: now, calendar: calendar) else { return }
        morning.lastStart = nil
        morning.lastAnswer = nil
    }

    /// Opening the app now should start the routine: around its start time, once a day.
    public func startsOnOpening(at now: Date, calendar: Calendar) -> Bool {
        guard morning.startsOnOpen, run == nil, let start = morningStart(on: now, calendar: calendar) else { return false }
        if let last = morning.lastStart, calendar.isDate(last, inSameDayAs: now) { return false }
        return now >= start.addingTimeInterval(-Self.early) && now <= start.addingTimeInterval(Self.late)
    }
}

/// Everything the app saves.
public struct AppData: Codable, Equatable, Sendable {
    public var version = 1
    public var tasks: [RoutineTask]
    public var run: RoutineRun?
    /// Millilitres drunk, by day ("2026-12-23").
    public var water: [String: Int]
    public var todos: [TodoItem]
    public var lists: [TodoList]
    public var morning: MorningSettings
    public var running = RunSettings()
    /// Shows ready-made routines on the start screen. Off until the person asks for it.
    public var suggestsPresets = false
    public var folders: [TodoFolder] = []
    public var bin: [BinItem] = []
    public var binSettings = BinSettings()
    public var reminders = ReminderSettings()
    public var vault: VaultLink?
    public var events = CalendarSettings()
    public var todoView = TodoView()
    /// How cards and buttons are shaped.
    public var corners = CornerStyle.smooth
    /// How it shows what is done and what lies ahead.
    public var look = Look.dawn
    public var inkTone = InkTone.white
    /// Original by day, and the lines after sunset.
    public var linesAtNight = false
    /// How clear or dark its glass is, see `GlassTone`.
    public var glass = 0.0
    /// How a routine task opens.
    public var editStyle = EditStyle.cards
    /// Today's finished routines, one for each profile at most.
    public var routineResults: [RoutineResult] = []
    /// Packs made here, to share again.
    public var packs: [OwnPack] = []
    /// The person has seen what the app does and answered its one question.
    public var hasSeenIntro = false
    public var mainProfile = RoutineProfile(id: RoutineProfile.mainID, name: "Personal")
    /// Every profile but the main one.
    public var profiles: [RoutineProfile] = []
    /// The profile in use on days that nothing else decides. Nil is the main one.
    public var currentProfile: UUID?
    /// Profiles chosen for one date, by day ("2027-05-27").
    public var profileDays: [String: UUID] = [:]
    /// XP and levels.
    public var journey = Journey()
    /// Tasks for right now, which go by themselves.
    public var quick: [QuickTask] = []
    /// Those that are over, see `quickHistory`.
    public internal(set) var quickRecords: [QuickRecord] = []
    /// A task of the routine whose time is being taken.
    public var track: TimeTrack?
    /// What the Dynamic Island and the Lock Screen may show.
    public var live = LiveSettings()

    public init(tasks: [RoutineTask] = [], run: RoutineRun? = nil, water: [String: Int] = [:], todos: [TodoItem] = [],
                lists: [TodoList] = [], morning: MorningSettings = MorningSettings()) {
        self.tasks = tasks
        self.run = run
        self.water = water
        self.todos = todos
        self.lists = lists
        self.morning = morning
    }

    /// Written out so that files saved before a value existed still open.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        tasks = try values.decode([RoutineTask].self, forKey: .tasks)
        run = try values.decodeIfPresent(RoutineRun.self, forKey: .run)
        water = try values.decode([String: Int].self, forKey: .water)
        todos = try values.decode([TodoItem].self, forKey: .todos)
        lists = try values.decode([TodoList].self, forKey: .lists)
        morning = try values.decode(MorningSettings.self, forKey: .morning)
        running = try values.decodeIfPresent(RunSettings.self, forKey: .running) ?? RunSettings()
        suggestsPresets = try values.decodeIfPresent(Bool.self, forKey: .suggestsPresets) ?? false
        folders = try values.decodeIfPresent([TodoFolder].self, forKey: .folders) ?? []
        bin = try values.decodeIfPresent([BinItem].self, forKey: .bin) ?? []
        binSettings = try values.decodeIfPresent(BinSettings.self, forKey: .binSettings) ?? BinSettings()
        reminders = try values.decodeIfPresent(ReminderSettings.self, forKey: .reminders) ?? ReminderSettings()
        vault = try values.decodeIfPresent(VaultLink.self, forKey: .vault)
        events = try values.decodeIfPresent(CalendarSettings.self, forKey: .events) ?? CalendarSettings()
        todoView = try values.decodeIfPresent(TodoView.self, forKey: .todoView) ?? TodoView()
        routineResults = try values.decodeIfPresent([RoutineResult].self, forKey: .routineResults) ?? []
        packs = try values.decodeIfPresent([OwnPack].self, forKey: .packs) ?? []
        hasSeenIntro = try values.decodeIfPresent(Bool.self, forKey: .hasSeenIntro) ?? false
        mainProfile = try values.decodeIfPresent(RoutineProfile.self, forKey: .mainProfile) ?? mainProfile
        profiles = try values.decodeIfPresent([RoutineProfile].self, forKey: .profiles) ?? []
        currentProfile = try values.decodeIfPresent(UUID.self, forKey: .currentProfile)
        profileDays = try values.decodeIfPresent([String: UUID].self, forKey: .profileDays) ?? [:]
        journey = try values.decodeIfPresent(Journey.self, forKey: .journey) ?? Journey()
        quick = try values.decodeIfPresent([QuickTask].self, forKey: .quick) ?? []
        quickRecords = try values.decodeIfPresent([QuickRecord].self, forKey: .quickRecords) ?? []
        track = try values.decodeIfPresent(TimeTrack.self, forKey: .track)
        live = try values.decodeIfPresent(LiveSettings.self, forKey: .live) ?? LiveSettings()
        // A style that only a later version knows must not make the whole file unreadable.
        corners = try values.decodeIfPresent(String.self, forKey: .corners).flatMap(CornerStyle.init) ?? .smooth
        look = try values.decodeIfPresent(String.self, forKey: .look).flatMap(Look.init) ?? .dawn
        inkTone = try values.decodeIfPresent(String.self, forKey: .inkTone).flatMap(InkTone.init) ?? .white
        linesAtNight = try values.decodeIfPresent(Bool.self, forKey: .linesAtNight) ?? false
        glass = try values.decodeIfPresent(Double.self, forKey: .glass) ?? 0
        editStyle = try values.decodeIfPresent(String.self, forKey: .editStyle).flatMap(EditStyle.init) ?? .cards
    }

    public func tasks(on date: Date, calendar: Calendar) -> [RoutineTask] {
        let weekday = calendar.component(.weekday, from: date)
        return tasks(in: profile(on: date, calendar: calendar).id).filter { $0.weekdays.contains(weekday) }
    }

    /// How long these take one after another, in seconds, with the cooldowns between them.
    public func duration(of tasks: [RoutineTask]) -> TimeInterval {
        tasks.reduce(0) { $0 + $1.duration } + Double(tasks.dropLast().reduce(0) { $0 + cooldown(after: $1) })
    }

    /// Between this task and whatever comes next, in seconds.
    public func cooldown(after task: RoutineTask) -> Int { max(0, task.cooldown ?? running.cooldown) }

    /// The same in minutes, rounded up.
    public func minutes(of tasks: [RoutineTask]) -> Int { Int((duration(of: tasks) / 60).rounded(.up)) }

    // Changes also count for a routine that is going, from its next cooldown on.

    /// Every cooldown in every routine.
    public mutating func setCooldown(_ seconds: Int) {
        running.cooldown = max(0, seconds)
        run?.cooldown = running.cooldown
        for index in tasks.indices {
            tasks[index].cooldown = nil
            run?.setCooldown(nil, after: tasks[index].id)
        }
    }

    /// Only the one after this task.
    public mutating func setCooldown(_ seconds: Int, after id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].cooldown = max(0, seconds)
        run?.setCooldown(tasks[index].cooldown, after: id)
    }

    /// Every cooldown in one routine.
    public mutating func setCooldowns(_ seconds: Int, in profile: UUID) {
        for task in tasks(in: profile) { setCooldown(seconds, after: task.id) }
    }

    /// Nil when they differ. What the last task remembers does not count, because nothing comes after it.
    public func commonCooldown(in profile: UUID) -> Int? {
        let lengths = Set(tasks(in: profile).dropLast().map { cooldown(after: $0) })
        return lengths.count > 1 ? nil : lengths.first ?? running.cooldown
    }

    /// The same for all routines.
    public var commonCooldown: Int? {
        let lengths = Set(allProfiles.flatMap { tasks(in: $0.id).dropLast().map { cooldown(after: $0) } })
        return lengths.count > 1 ? nil : lengths.first ?? running.cooldown
    }

    /// A new task goes along with the others in its routine. Nil is the usual one.
    public func cooldownForNewTask(in profile: UUID) -> Int? {
        let own = Set(tasks(in: profile).map(\.cooldown))
        return own.count == 1 ? own.first ?? nil : nil
    }

    /// Moves the run and repeating to-dos to where they should be now. Returns true when something changed.
    @discardableResult
    public mutating func refresh(now: Date, calendar: Calendar) -> Bool {
        var changed = run?.catchUp(to: now) ?? false
        if let ended = run?.endedAt, calendar.startOfDay(for: ended) < calendar.startOfDay(for: now) {
            run = nil
            changed = true
        }
        // A pause nobody came back to must not hold up the next day's routine.
        if let run, run.pauseLength(at: now) > 4 * 3600, let paused = run.pausedAt, !calendar.isDate(paused, inSameDayAs: now) {
            self.run = nil
            changed = true
        }
        if emptyExpired(now: now, calendar: calendar) { changed = true }
        if forgetPastDays(now: now, calendar: calendar) { changed = true }
        if forgetQuick(now: now) { changed = true }
        if forgetTrack(now: now) { changed = true }
        for i in todos.indices where todos[i].rollOver(now: now, calendar: calendar) { changed = true }
        return changed
    }

    // MARK: Water

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public func waterML(on date: Date, calendar: Calendar) -> Int { water[Self.dayKey(date, calendar: calendar)] ?? 0 }

    public mutating func setWater(ml: Int, on date: Date, calendar: Calendar) {
        water[Self.dayKey(date, calendar: calendar)] = max(0, ml)
    }
}

/// Reads and writes the app's one file.
public struct DataFile: Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }

    /// The file is there, but iOS does not give it out, such as before the phone was unlocked once. It may be fine later.
    public struct Locked: Error {}

    /// Nil when nothing was saved yet. A file that can't be understood is set aside, never overwritten.
    public func load() throws -> AppData? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let bytes = try? Data(contentsOf: url) else { throw Locked() }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .custom { decoder in
                let text = try decoder.singleValueContainer().decode(String.self)
                guard let date = try? Date(text, strategy: Self.dates) else {
                    throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a date: \(text)"))
                }
                return date
            }
            return try decoder.decode(AppData.self, from: bytes)
        } catch {
            try setAside()
            throw error
        }
    }

    /// Keeps the file under another name, so a new one can be started.
    public func setAside() throws {
        let aside = url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
        try FileManager.default.moveItem(at: url, to: aside)
    }

    public func save(_ data: AppData) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Self.dates))
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(data).write(to: url, options: .atomic)
    }

    private static let dates = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
}
