import Foundation

/// What the comet looks like. Each stage begins at a level.
public enum Stage: Int, Codable, CaseIterable, Comparable, Sendable {
    case stardust = 1, meteor = 5, comet = 10, brightComet = 20, starShard = 30, crystal = 40, dawnCrystal = 50

    public init(level: Int) { self = Self.allCases.last { $0.rawValue <= level } ?? .stardust }

    public var firstLevel: Int { rawValue }
    public var next: Stage? { Self.allCases.first { $0 > self } }
    public static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
}

/// What the phone's clocks say at one moment. Anyone can set the date in iOS Settings, but not the time since the phone was switched on.
public struct ClockReading: Codable, Equatable, Sendable {
    public var date: Date
    /// Seconds since the phone was switched on, also while it sleeps.
    public var uptime: TimeInterval
    /// Another one every time the phone is switched on. Nil when iOS doesn't tell.
    public var boot: String?

    public init(date: Date, uptime: TimeInterval, boot: String?) {
        self.date = date
        self.uptime = uptime
        self.boot = boot
    }
}

/// The XP, and what was already paid. XP only ever goes up, and nothing outside the app can add to it.
public struct Journey: Codable, Equatable, Sendable {
    public enum Source: String, Codable, CaseIterable, Sendable {
        case tasks, routine, todos, water, streak

        /// The most it can pay in a day. Together 100.
        public var limit: Int {
            switch self {
            case .tasks: 60
            case .todos: 15
            case .routine, .streak: 10
            case .water: 5
            }
        }
    }

    public private(set) var xp = 0
    /// Days in a row with something done in the routine. Days without tasks don't break it.
    public private(set) var streak = 0
    /// The last day on which the routine paid ("2026-12-23").
    public private(set) var lastRoutineDay: String?

    // Today, and what it paid so far.
    public private(set) var day: String?
    private var paid: [String: Int] = [:]
    private var tasksPaid: [UUID: Int] = [:]
    private var todosPaid: Set<UUID> = []

    /// To-dos that paid once. They never do again, unless they repeat.
    private var todosDone: Set<UUID> = []
    /// To-dos that are not on the list for long yet, and since when.
    private var newTodos: [UUID: Date] = [:]

    // The run that is going.
    private var fullTasks: Set<UUID> = []
    private var current: UUID?
    private var currentSince: Date?

    // What the person chose, after level 50.
    /// Which crystal flies between the tabs. Nil is always the newest.
    public var chosenCrystal: Int?
    /// The crystal is not to be seen on the routine page.
    public var hidesCrystal = false
    /// The moment at level 50 was shown.
    public var sawDawn = false

    private var clock: ClockReading?
    private var lastLook: Date?

    /// The rest is only for tests and samples.
    public init(xp: Int = 0, streak: Int = 0, day: String? = nil, paid: [Source: Int] = [:]) {
        self.xp = max(0, xp)
        self.streak = streak
        self.day = day
        lastRoutineDay = day
        self.paid = Dictionary(uniqueKeysWithValues: paid.map { ($0.key.rawValue, $0.value) })
    }

    // MARK: Levels

    public static let topLevel = 50
    /// What every small crystal around the last stage costs, and how many of them make a sun.
    public static let xpForRay = 1900, raysForSun = 12

    /// From level n to the next costs 20 + 17n.
    public static func xp(toReach level: Int) -> Int {
        let steps = max(1, min(level, topLevel)) - 1
        return 20 * steps + 17 * steps * (steps + 1) / 2
    }

    public static func level(at xp: Int) -> Int { (1...topLevel).last { Self.xp(toReach: $0) <= xp } ?? 1 }

    public var level: Int { Self.level(at: xp) }
    public var stage: Stage { Stage(level: level) }
    public var xpInLevel: Int { xp - Self.xp(toReach: level) }
    /// What the whole level costs. 0 at the last one.
    public var xpForLevel: Int { Self.xp(toReach: level + 1) - Self.xp(toReach: level) }
    /// How far it is to the next level, 0 to 1.
    public var fraction: Double { xpForLevel == 0 ? 1 : Double(xpInLevel) / Double(xpForLevel) }

    private var raysEver: Int { max(0, xp - Self.xp(toReach: Self.topLevel)) / Self.xpForRay }
    /// Small crystals around the current one.
    public var rays: Int { raysEver % Self.raysForSun }
    /// Finished crystals. They stay in the sky.
    public var suns: Int { raysEver / Self.raysForSun }
    /// How far it is to the next small crystal, 0 to 1, and in XP.
    public var rayFraction: Double { Double(max(0, xp - Self.xp(toReach: Self.topLevel)) % Self.xpForRay) / Double(Self.xpForRay) }
    public var xpToRay: Int { Self.xpForRay - max(0, xp - Self.xp(toReach: Self.topLevel)) % Self.xpForRay }
    /// The one that is growing.
    public var newest: Crystal { Crystal(suns) }
    /// The one that flies between the tabs.
    public var flying: Crystal { Crystal(min(max(0, chosenCrystal ?? suns), suns)) }

    /// What it paid on the last day that paid anything.
    func earned(_ source: Source) -> Int { paid[source.rawValue] ?? 0 }

    // MARK: Paying

    /// How long a to-do has to be on the list before it pays.
    static let patience: TimeInterval = 600

    private mutating func pay(_ source: Source, _ amount: Int) {
        let amount = max(0, min(amount, source.limit - earned(source)))
        guard amount > 0 else { return }
        paid[source.rawValue, default: 0] += amount
        xp += amount
    }

    /// The real time. While the phone stays on, only the time that went by counts, whatever its date was set to.
    private mutating func realTime(_ reading: ClockReading) -> Date {
        if let clock, let boot = clock.boot, boot == reading.boot, reading.uptime >= clock.uptime {
            return clock.date.addingTimeInterval(reading.uptime - clock.uptime)
        }
        clock = reading
        return reading.date
    }

    /// Returns false on a day that is already over: it pays nothing more.
    private mutating func open(_ now: Date, calendar: Calendar) -> Bool {
        let today = AppData.dayKey(now, calendar: calendar)
        guard let day, day != today else {
            self.day = today
            return true
        }
        // One day back is another time zone. More than that, and the date was wrong before.
        if today < day, AppData.dayKey(now.addingTimeInterval(86_400), calendar: calendar) >= day { return false }
        self.day = today
        paid = [:]
        tasksPaid = [:]
        todosPaid = []
        return true
    }

    mutating func update(from old: AppData, to new: AppData, clock reading: ClockReading, calendar: Calendar) {
        let now = realTime(reading)
        if open(now, calendar: calendar) {
            payTodos(old, new, at: now)
            payTasks(old, new, at: now)
            payStreak(new, at: now, calendar: calendar)
            payWater(old, new, at: now, date: reading.date, calendar: calendar)
        }
        follow(old, new, at: now, date: reading.date)
        lastLook = now
    }

    private mutating func payTodos(_ old: AppData, _ new: AppData, at now: Date) {
        newTodos = newTodos.filter { now >= $0.value && now.timeIntervalSince($0.value) < Self.patience }
        guard old.todos != new.todos else { return }
        let before = Dictionary(old.todos.map { ($0.id, $0.isDone) }, uniquingKeysWith: { first, _ in first })
        for item in new.todos {
            guard let wasDone = before[item.id] else {
                newTodos[item.id] = now
                continue
            }
            guard item.isDone, !wasDone, newTodos[item.id] == nil, !todosPaid.contains(item.id),
                  item.repeats != .never || !todosDone.contains(item.id) else { continue }
            todosPaid.insert(item.id)
            todosDone.insert(item.id)
            pay(.todos, 3)
        }
        // Those that are gone for good can't come back.
        todosDone.formIntersection(new.todos.map(\.id) + new.bin.map(\.id))
    }

    /// 2 for every planned minute, 10 at most. In full once half of its time went by.
    static func worth(_ task: RoutineTask) -> Int { min(10, 2 * task.minutes) }

    private mutating func payTasks(_ old: AppData, _ new: AppData, at now: Date) {
        guard let run = new.run else { return }
        if old.run?.isOver ?? true, !run.isOver { fullTasks = [] }
        let ticked = run.finished.subtracting(old.run?.finished ?? [])
        for task in run.tasks where ticked.contains(task.id) {
            // By its own timer, but never more than really went by.
            let since = current == task.id ? currentSince : lastLook
            let ran = min(run.ran[task.id] ?? 0, since.map { max(0, now.timeIntervalSince($0)) } ?? 0)
            let amount = Int(Double(Self.worth(task)) * min(1, ran / (task.duration / 2)))
            if amount == Self.worth(task) { fullTasks.insert(task.id) }
            let before = tasksPaid[task.id] ?? 0
            guard amount > before else { continue }
            tasksPaid[task.id] = amount
            pay(.tasks, amount - before)
        }
        if run.isOver, !ticked.isEmpty || old.run?.isOver == false, run.tasks.count >= 3, fullTasks.isSuperset(of: run.tasks.map(\.id)) { pay(.routine, 10) }
    }

    private mutating func payStreak(_ new: AppData, at now: Date, calendar: Calendar) {
        guard earned(.tasks) >= 5, let day, lastRoutineDay != day else { return }
        streak = rowGoesOn(new, at: now, calendar: calendar) ? streak + 1 : 1
        lastRoutineDay = day
        pay(.streak, 2 * min(5, streak))
    }

    /// No day with tasks was missed since the routine last paid.
    func rowGoesOn(_ data: AppData, at now: Date, calendar: Calendar) -> Bool {
        var date = now
        for _ in 0..<14 {
            guard let earlier = calendar.date(byAdding: .day, value: -1, to: date) else { return false }
            date = earlier
            if AppData.dayKey(date, calendar: calendar) == lastRoutineDay { return true }
            if !data.tasks(on: date, calendar: calendar).isEmpty { return false }
        }
        return false
    }

    private mutating func payWater(_ old: AppData, _ new: AppData, at now: Date, date: Date, calendar: Calendar) {
        let drunk = new.waterML(on: date, calendar: calendar)
        guard drunk > old.waterML(on: date, calendar: calendar) else { return }
        for task in new.tasks(on: date, calendar: calendar) {
            if case .water(let bottleML, let goal) = task.kind, drunk >= bottleML * goal { return pay(.water, 5) }
        }
    }

    /// Notes since when the current task can have been going at the longest.
    private mutating func follow(_ old: AppData, _ new: AppData, at now: Date, date: Date) {
        // One whose time ran out can still be confirmed.
        guard let run = new.run, let start = run.taskStart else { return current = nil }
        guard run.current.id != current else { return }
        current = run.current.id
        let started = now.addingTimeInterval(-max(0, date.timeIntervalSince(start)))
        currentSince = max(started, min(now, lastLook ?? now))
    }
}

extension AppData {
    /// Nil is all of it together.
    public func xpToday(from source: Journey.Source? = nil, at now: Date, calendar: Calendar) -> Int {
        guard journey.day == Self.dayKey(now, calendar: calendar) else { return 0 }
        return (source.map { [$0] } ?? Journey.Source.allCases).reduce(0) { $0 + journey.earned($1) }
    }

    public func daysInARow(at now: Date, calendar: Calendar) -> Int {
        let isToday = journey.lastRoutineDay == Self.dayKey(now, calendar: calendar)
        return isToday || journey.rowGoesOn(self, at: now, calendar: calendar) ? journey.streak : 0
    }

    /// Pays XP for what changed since `old`. Called after every change, before it is kept.
    public mutating func earn(since old: AppData, clock: ClockReading, calendar: Calendar) {
        journey.update(from: old, to: self, clock: clock, calendar: calendar)
    }
}
