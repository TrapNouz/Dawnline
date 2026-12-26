import Foundation

/// Routines in a file that can be sent to someone else. It holds what they do, never who used them or when.
public struct Pack: Equatable, Sendable {
    public struct Routine: Equatable, Sendable {
        public var name: String
        public var symbol: String
        /// Weekdays on which it is meant to be used by itself. Only a suggestion.
        public var weekdays: Set<Int>
        /// The start time it is meant for, in minutes after midnight. Only a suggestion.
        public var start: Int?
        public var tasks: [RoutineTask]

        public init(name: String, symbol: String, weekdays: Set<Int> = [], start: Int? = nil, tasks: [RoutineTask]) {
            self.name = name
            self.symbol = symbol
            self.weekdays = weekdays
            self.start = start
            self.tasks = tasks
        }

        public var minutes: Int { (tasks.reduce(0) { $0 + $1.length } + 59) / 60 }
        public var suggestsTimes: Bool { !weekdays.isEmpty || start != nil }
    }

    public var name: String
    public var about: String
    public var author: String
    public var symbol: String
    public var tint: Tint
    public var routines: [Routine]

    public init(name: String, about: String = "", author: String = "", symbol: String = Pack.symbol, tint: Tint = .orange, routines: [Routine]) {
        self.name = name
        self.about = about
        self.author = author
        self.symbol = symbol
        self.tint = tint
        self.routines = routines
    }

    public static let symbol = "shippingbox.fill"
    public static let fileExtension = "dawnline"
    /// Far more than any real pack needs.
    public static let maxBytes = 1_000_000, maxRoutines = 20, maxTasks = 100
    static let maxName = 80, maxAbout = 500

    public enum Problem: Error, Equatable, Sendable {
        case notAPack, tooLarge, newer, empty
        /// The file itself could not be opened.
        case unreadable
    }
}

// MARK: The file

extension Pack {
    private static let format = 1

    /// The words in the file are part of the format: a pack made today has to open in every later version.
    private struct File: Codable {
        struct Water: Codable {
            var bottle: Int
            var goal: Int
        }
        struct Task: Codable {
            var name: String
            var icon: String?
            var minutes: Int
            var days: [Int]?
            var water: Water?
            /// Seconds before the next task. Not in files from before 1.7.0.
            var cooldown: Int?
            /// On top of the minutes. Only for a time that was tracked, from 2.6.0 on.
            var seconds: Int?
        }
        struct Routine: Codable {
            var name: String
            var icon: String?
            var days: [Int]?
            var start: Int?
            var tasks: [Task]
        }
        var dawnline: Int
        var name: String
        var about: String?
        var author: String?
        var icon: String?
        var color: String?
        var routines: [Routine]
    }

    private struct Header: Decodable { var dawnline: Int }

    public func fileData() throws -> Data {
        func days(_ weekdays: Set<Int>) -> [Int]? { weekdays.isEmpty || weekdays == RoutineTask.everyDay ? nil : weekdays.sorted() }
        let file = File(dawnline: Self.format, name: name, about: about.isEmpty ? nil : about, author: author.isEmpty ? nil : author, icon: symbol, color: tint.rawValue,
                        routines: routines.map { routine in
            File.Routine(name: routine.name, icon: routine.symbol, days: routine.weekdays.isEmpty ? nil : routine.weekdays.sorted(), start: routine.start, tasks: routine.tasks.map { task in
                var water: File.Water?
                if case .water(let bottleML, let goal) = task.kind { water = .init(bottle: bottleML, goal: goal) }
                return File.Task(name: task.name, icon: task.symbol, minutes: task.minutes, days: days(task.weekdays), water: water, cooldown: task.cooldown,
                                 seconds: task.length % 60 == 0 ? nil : task.length % 60)
            })
        })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    /// Anyone can write such a file, so everything in it is checked and nothing is taken as it is.
    public init(fileData: Data) throws(Problem) {
        guard fileData.count <= Self.maxBytes else { throw .tooLarge }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: fileData), header.dawnline >= 1 else { throw .notAPack }
        guard header.dawnline <= Self.format else { throw .newer }
        guard let file = try? decoder.decode(File.self, from: fileData) else { throw .notAPack }
        guard file.routines.count <= Self.maxRoutines, file.routines.allSatisfy({ $0.tasks.count <= Self.maxTasks }) else { throw .tooLarge }

        let known = Set(IconCatalog.all.map(\.symbol))
        func icon(_ symbol: String?, for name: String, else fallback: String) -> String {
            if let symbol, known.contains(symbol) { return symbol }
            return IconCatalog.match(name) ?? fallback
        }
        func days(_ list: [Int]?) -> Set<Int> { Set(list ?? []).intersection(RoutineTask.everyDay) }

        name = file.name.tidy(Self.maxName)
        about = (file.about ?? "").tidy(Self.maxAbout)
        author = (file.author ?? "").tidy(Self.maxName)
        tint = file.color.flatMap(Tint.init) ?? .orange
        symbol = icon(file.icon, for: file.name, else: Self.symbol)
        routines = file.routines.compactMap { routine in
            let tasks = routine.tasks.compactMap { task -> RoutineTask? in
                let name = task.name.tidy(Self.maxName)
                guard !name.isEmpty else { return nil }
                let days = days(task.days)
                let kind: TaskKind = task.water.map { .water(bottleML: min(1500, max(100, $0.bottle)), goal: min(12, max(1, $0.goal))) } ?? .timed
                var clean = RoutineTask(name: name, symbol: icon(task.icon, for: name, else: "sun.max.fill"), minutes: min(180, max(1, task.minutes)),
                                        kind: kind, weekdays: days.isEmpty ? RoutineTask.everyDay : days)
                if let seconds = task.seconds, (1...59).contains(seconds) { clean.length = min(180, max(0, task.minutes)) * 60 + seconds }
                clean.cooldown = task.cooldown.map { min(3600, max(0, $0)) }
                return clean
            }
            guard !tasks.isEmpty else { return nil }
            let name = routine.name.tidy(Self.maxName)
            return Routine(name: name, symbol: icon(routine.icon, for: name, else: "sun.horizon.fill"), weekdays: days(routine.days),
                           start: routine.start.flatMap { (0..<1440).contains($0) ? $0 : nil }, tasks: tasks)
        }
        guard !routines.isEmpty else { throw .empty }
        if name.isEmpty { name = routines[0].name.isEmpty ? "Pack" : routines[0].name }
        for i in routines.indices where routines[i].name.isEmpty { routines[i].name = name }
    }

    /// Safe on every system, and still readable.
    public var fileName: String {
        let safe = String(name.map { $0.isLetter || $0.isNumber || " -_".contains($0) ? $0 : " " }).split(separator: " ").joined(separator: " ")
        return (safe.isEmpty ? "Pack" : String(safe.prefix(60))) + "." + Self.fileExtension
    }
}

extension String {
    /// One line, without characters that are invisible or turn the text around.
    func tidy(_ limit: Int) -> String {
        let visible = unicodeScalars.map { scalar -> Character in
            switch scalar.properties.generalCategory {
            case .control, .lineSeparator, .paragraphSeparator: " "
            default: Character(scalar)
            }
        }
        let hidden: Set<Unicode.Scalar> = ["\u{202A}", "\u{202B}", "\u{202C}", "\u{202D}", "\u{202E}", "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}", "\u{200E}", "\u{200F}", "\u{FEFF}"]
        var text = String.UnicodeScalarView()
        for character in visible { text.append(contentsOf: character.unicodeScalars.filter { !hidden.contains($0) }) }
        return String(String(text).split(separator: " ").joined(separator: " ").prefix(limit))
    }
}

// MARK: Making and adding

/// A pack someone made here. It points at routines, so sharing it again sends them as they are now.
public struct OwnPack: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var about: String
    public var author: String
    public var symbol: String
    public var tint: Tint
    public var profiles: [UUID]
    /// Also gives the profiles' weekdays and start times.
    public var includesTimes: Bool

    public init(id: UUID = UUID(), name: String, about: String = "", author: String = "", symbol: String = Pack.symbol, tint: Tint = .orange,
                profiles: [UUID], includesTimes: Bool = false) {
        self.id = id
        self.name = name
        self.about = about
        self.author = author
        self.symbol = symbol
        self.tint = tint
        self.profiles = profiles
        self.includesTimes = includesTimes
    }
}

/// Where the routines of a pack go.
public enum PackTarget: Equatable, Sendable {
    /// Each one becomes a profile. Weekdays and start times are only used when asked for.
    case newProfiles(withTimes: Bool)
    /// Each one becomes a routine of that profile's days.
    case newRoutines(in: UUID, withTimes: Bool)
    case tasks(of: UUID, replacing: Bool)
}

extension AppData {
    /// Nil when none of its profiles has tasks any more.
    public func pack(_ own: OwnPack) -> Pack? {
        let chosen = allRoutines.filter { own.profiles.contains($0.id) && !tasks(in: $0.id).isEmpty }
        guard !chosen.isEmpty else { return nil }
        return Pack(name: own.name, about: own.about, author: own.author, symbol: own.symbol, tint: own.tint, routines: chosen.map { routine in
            // One routine on its own goes by the name of the pack: "Personal" would say nothing to someone else.
            let isAlone = chosen.count == 1, times = own.includesTimes ? timesToShare(of: routine) : (weekdays: [], start: nil)
            return Pack.Routine(name: isAlone ? own.name : fullName(of: routine), symbol: isAlone ? own.symbol : symbolToShare(of: routine),
                                weekdays: times.weekdays, start: times.start, tasks: tasks(in: routine.id).map { task in
                var copy = RoutineTask(name: task.name, symbol: task.symbol, minutes: task.minutes, kind: task.kind, weekdays: task.weekdays)
                copy.length = task.length
                // Someone else has another usual one.
                copy.cooldown = cooldown(after: task)
                return copy
            })
        })
    }

    /// The days and the start time a pack can give along. The general start time says nothing about a routine, so it stays here.
    public func timesToShare(of routine: DayRoutine) -> (weekdays: Set<Int>, start: Int?) {
        let profile = profile(routine.profile)
        return (profile.weekdays, routine.isFirst && !hasSeveralRoutines(in: profile.id) ? profile.minutes : routine.minutes)
    }

    /// A profile with one routine goes by its own icon.
    public func symbolToShare(of routine: DayRoutine) -> String { hasSeveralRoutines(in: routine.profile) ? routine.symbol : profile(routine.profile).symbol }

    /// Adds the chosen routines. What is already there stays, unless one routine is to be replaced.
    public mutating func add(_ pack: Pack, routines chosen: Set<Int>, to target: PackTarget) {
        let picked = pack.routines.enumerated().filter { chosen.contains($0.offset) }.map(\.element)
        guard !picked.isEmpty else { return }
        /// New tasks each time, so a pack can be added more than once.
        func insert(_ routine: Pack.Routine, into profile: UUID) {
            tasks += routine.tasks.map { task in
                var new = RoutineTask(name: task.name, symbol: task.symbol, minutes: task.minutes, kind: task.kind, weekdays: task.weekdays)
                new.length = task.length
                new.profileID = profile == RoutineProfile.mainID ? nil : profile
                new.cooldown = task.cooldown
                return new
            }
        }
        switch target {
        case .newProfiles(let withTimes):
            for routine in picked {
                // A pack never takes a weekday away from a profile that has it.
                let taken = allProfiles.reduce(into: Set<Int>()) { $0.formUnion($1.weekdays) }
                let profile = RoutineProfile(name: routine.name, symbol: routine.symbol, weekdays: withTimes ? routine.weekdays.subtracting(taken) : [], minutes: withTimes ? routine.start : nil)
                save(profile)
                insert(routine, into: profile.id)
            }
        case .newRoutines(let profile, let withTimes):
            for routine in picked {
                let new = DayRoutine(name: routine.name, symbol: routine.symbol, profile: profile, minutes: withTimes ? routine.start : nil)
                save(new)
                insert(routine, into: new.id)
            }
        case .tasks(let profile, let replacing):
            if replacing { tasks.removeAll { ($0.profileID ?? RoutineProfile.mainID) == profile } }
            for routine in picked { insert(routine, into: profile) }
        }
    }

    public mutating func save(_ own: OwnPack) {
        if let i = packs.firstIndex(where: { $0.id == own.id }) { packs[i] = own } else { packs.append(own) }
    }
}
