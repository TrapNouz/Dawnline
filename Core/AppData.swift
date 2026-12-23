import Foundation

public struct MorningSettings: Codable, Equatable, Sendable {
    /// Minutes after midnight.
    public var minutes: Int
    public var reminds: Bool
    public init(minutes: Int = 7 * 60, reminds: Bool = false) {
        self.minutes = minutes
        self.reminds = reminds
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

    public init(tasks: [RoutineTask] = [], run: RoutineRun? = nil, water: [String: Int] = [:], todos: [TodoItem] = [],
                lists: [TodoList] = [], morning: MorningSettings = MorningSettings()) {
        self.tasks = tasks
        self.run = run
        self.water = water
        self.todos = todos
        self.lists = lists
        self.morning = morning
    }

    /// A routine to start from, so the first morning is not an empty screen.
    public static func starter() -> AppData {
        AppData(tasks: [
            RoutineTask(name: "Drink water", symbol: "drop.fill", minutes: 2, kind: .water(bottleML: 500, goal: 4)),
            RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 5),
            RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10),
            RoutineTask(name: "Get dressed", symbol: "tshirt.fill", minutes: 5),
            RoutineTask(name: "Breakfast", symbol: "cup.and.saucer.fill", minutes: 12)
        ])
    }

    public func tasks(on date: Date, calendar: Calendar) -> [RoutineTask] {
        let weekday = calendar.component(.weekday, from: date)
        return tasks.filter { $0.weekdays.contains(weekday) }
    }

    /// Moves the run and repeating to-dos to where they should be now. Returns true when something changed.
    @discardableResult
    public mutating func refresh(now: Date, calendar: Calendar) -> Bool {
        var changed = run?.catchUp(to: now) ?? false
        if let ended = run?.endedAt, calendar.startOfDay(for: ended) < calendar.startOfDay(for: now) {
            run = nil
            changed = true
        }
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

    /// Nil when nothing was saved yet. A file that can't be read is set aside, never overwritten.
    public func load() throws -> AppData? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let bytes = try Data(contentsOf: url)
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
            let aside = url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try FileManager.default.moveItem(at: url, to: aside)
            throw error
        }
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
