import Foundation

public enum Tint: String, Codable, CaseIterable, Sendable {
    case orange, blue, green, pink, violet, gray
}

public enum Repeat: String, Codable, CaseIterable, Sendable {
    case never, daily, weekdays, weekly, monthly
}

public enum Priority: Int, Codable, CaseIterable, Comparable, Sendable {
    case none, low, medium, high
    public static func < (a: Priority, b: Priority) -> Bool { a.rawValue < b.rawValue }
}

public struct TodoItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var notes: String
    public var symbol: String
    public var tint: Tint
    public private(set) var due: Date?
    /// False when only the day matters.
    public private(set) var hasTime: Bool
    public var reminds: Bool
    public private(set) var repeats: Repeat
    public var priority: Priority
    public private(set) var completedAt: Date?
    public var folderID: UUID?
    /// Set when this to-do is one of Apple's reminders.
    public var reminderID: String?
    /// The one of Apple's reminders this was copied from. The two have nothing to do with each other any more.
    public private(set) var copiedFrom: String?
    /// Its line in the Obsidian vault.
    public var vaultID: String?
    /// The list it is in there.
    public private(set) var listName: String?
    /// The first date of a repeating to-do. Months are counted from here, so the 31st stays the 31st.
    private var anchor: Date?

    public init(id: UUID = UUID(), title: String, notes: String = "", symbol: String = "checkmark.circle.fill", tint: Tint = .orange,
                due: Date? = nil, hasTime: Bool = false, reminds: Bool = false, repeats: Repeat = .never, priority: Priority = .none) {
        self.id = id
        self.title = title
        self.notes = notes
        self.symbol = symbol
        self.tint = tint
        self.reminds = reminds
        self.priority = priority
        self.due = due
        self.hasTime = due != nil && hasTime
        self.repeats = due == nil ? .never : repeats
        anchor = due
    }

    public var isDone: Bool { completedAt != nil }

    /// Changes the schedule. A to-do without a date cannot repeat or remind.
    public mutating func schedule(due newDue: Date?, hasTime newHasTime: Bool, repeats newRepeats: Repeat) {
        if newDue != due || newRepeats != repeats { anchor = newDue }
        due = newDue
        hasTime = newDue != nil && newHasTime
        repeats = newDue == nil ? .never : newRepeats
        if newDue == nil { reminds = false }
    }

    public mutating func setDone(_ done: Bool, at now: Date) { completedAt = done ? now : nil }

    /// Someone changed the date by hand. A finished one that is given a new date, today or later, is to be done again.
    public mutating func reschedule(due newDue: Date?, hasTime newHasTime: Bool, repeats newRepeats: Repeat, now: Date, calendar: Calendar) {
        if isDone, let newDue, newDue != due, newDue >= calendar.startOfDay(for: now) { completedAt = nil }
        schedule(due: newDue, hasTime: newHasTime, repeats: newRepeats)
    }

    mutating func update(from reminder: RemoteReminder) {
        title = reminder.title
        notes = reminder.notes
        reminds = reminder.reminds
        priority = reminder.priority
        completedAt = reminder.completedAt
        listName = reminder.listName
        schedule(due: reminder.due, hasTime: reminder.hasTime, repeats: reminder.repeats)
    }

    /// Cuts the tie to its reminder.
    mutating func becomeOwn() {
        copiedFrom = reminderID
        reminderID = nil
        listName = nil
        // Reminders has the next one already, which is copied by itself.
        if isDone { repeats = .never }
    }

    /// The next date of a repeating to-do, after both its current date and the day it was done.
    public func nextDue(after date: Date, calendar: Calendar) -> Date? {
        guard repeats != .never, let due, let anchor else { return nil }
        let floor = max(calendar.startOfDay(for: due), calendar.startOfDay(for: date))
        // Starts just before the date it looks for. Counting from the first one would take longer every day.
        let passed = switch repeats {
        case .never: 0
        case .daily, .weekdays: calendar.dateComponents([.day], from: anchor, to: floor).day ?? 0
        case .weekly: (calendar.dateComponents([.day], from: anchor, to: floor).day ?? 0) / 7
        case .monthly: calendar.dateComponents([.month], from: anchor, to: floor).month ?? 0
        }
        let first = max(1, passed - 1)
        for step in first...(first + 20) {
            let candidate: Date?
            switch repeats {
            case .never: return nil
            case .daily, .weekdays: candidate = calendar.date(byAdding: .day, value: step, to: anchor)
            case .weekly: candidate = calendar.date(byAdding: .day, value: step * 7, to: anchor)
            case .monthly: candidate = calendar.date(byAdding: .month, value: step, to: anchor)
            }
            guard let candidate else { return nil }
            if repeats == .weekdays, !(2...6).contains(calendar.component(.weekday, from: candidate)) { continue }
            if calendar.startOfDay(for: candidate) > floor { return candidate }
        }
        return nil
    }

    /// Brings a repeating to-do back the day after it was done. Returns true when it changed.
    @discardableResult
    public mutating func rollOver(now: Date, calendar: Calendar) -> Bool {
        guard reminderID == nil, let completedAt, repeats != .never,
              calendar.startOfDay(for: completedAt) < calendar.startOfDay(for: now),
              let next = nextDue(after: completedAt, calendar: calendar) else { return false }
        due = next
        self.completedAt = nil
        return true
    }

    /// When the reminder rings for a given date: at its time, or at 9:00 when only the day matters.
    public func reminderDate(for date: Date, calendar: Calendar) -> Date? {
        hasTime ? date : calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date)
    }

    /// The next times this to-do should remind you. A repeating one keeps reminding on its later dates
    /// even when an earlier date was never ticked and the app was not opened since.
    public func upcomingReminders(now: Date, calendar: Calendar, count: Int = 7) -> [Date] {
        guard reminds, reminderID == nil, let due else { return [] }
        var dates: [Date] = []
        if !isDone, let fire = reminderDate(for: due, calendar: calendar), fire > now { dates.append(fire) }
        guard repeats != .never else { return dates }
        // Not done: today still counts, so look from yesterday on.
        var cursor = completedAt ?? calendar.date(byAdding: .day, value: -1, to: now) ?? now
        while dates.count < count, let next = nextDue(after: cursor, calendar: calendar) {
            if let fire = reminderDate(for: next, calendar: calendar), fire > now { dates.append(fire) }
            cursor = next
        }
        return dates
    }
}

public struct ListEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var isDone: Bool
    public init(id: UUID = UUID(), title: String, isDone: Bool = false) {
        self.id = id
        self.title = title
        self.isDone = isDone
    }
}

public struct TodoList: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var tint: Tint
    public var entries: [ListEntry]
    public var folderID: UUID?
    public var vaultID: String?
    /// Ticked items leave the list, as on a shopping list.
    public var removesDone = false
    /// Whether its items are in sight.
    public var isOpen = true
    public init(id: UUID = UUID(), name: String, symbol: String = "checklist", tint: Tint = .blue, entries: [ListEntry] = []) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.tint = tint
        self.entries = entries
    }

    /// Written out so that files saved before a value existed still open.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        symbol = try values.decode(String.self, forKey: .symbol)
        tint = try values.decode(Tint.self, forKey: .tint)
        entries = try values.decode([ListEntry].self, forKey: .entries)
        folderID = try values.decodeIfPresent(UUID.self, forKey: .folderID)
        vaultID = try values.decodeIfPresent(String.self, forKey: .vaultID)
        removesDone = try values.decodeIfPresent(Bool.self, forKey: .removesDone) ?? false
        isOpen = try values.decodeIfPresent(Bool.self, forKey: .isOpen) ?? true
    }

    public var doneCount: Int { entries.filter(\.isDone).count }
}

extension AppData {
    /// `recent` were ticked a moment ago and can still be unticked.
    public func hasDoneEntriesToRemove(except recent: Set<UUID>) -> Bool {
        lists.contains { list in list.removesDone && list.entries.contains { $0.isDone && !recent.contains($0.id) } }
    }

    public mutating func removeDoneEntries(except recent: Set<UUID>) {
        for index in lists.indices where lists[index].removesDone {
            lists[index].entries.removeAll { $0.isDone && !recent.contains($0.id) }
        }
    }
}

/// The to-do screen's groups.
public struct TodoSections: Equatable, Sendable {
    public var today: [TodoItem] = []
    public var upcoming: [TodoItem] = []
    public var done: [TodoItem] = []
    /// Lists outside any folder.
    public var lists: [TodoList] = []
    public var folders: [FolderSection] = []
    /// What was done today, the last one first, when it lies in the light.
    public var finished: [TodoItem] = []
    /// Lists outside any folder of which everything is ticked, when they lie in the light.
    public var finishedLists: [TodoList] = []

    /// How many were done today and went to the bin right after that.
    public var thrownAway = 0

    /// How many are still to be done today, items in lists included.
    public var openCount: Int {
        today.count { !$0.isDone } + folders.reduce(0) { $0 + $1.leftCount } + lists.reduce(0) { $0 + $1.entries.count - $1.doneCount }
    }
    /// How many were done today, and lie in the light.
    public var finishedCount: Int { finished.count + finishedLists.count }
    /// Nothing is left for today, and something was done. Then all of the page is day. One that was just ticked has to get there first.
    public var isDay: Bool { finishedCount + thrownAway > 0 && openCount == 0 && today.isEmpty && folders.allSatisfy(\.items.isEmpty) }

    /// To-dos for later days wait in one place on the page. For those who want that, each waits in the Upcoming of its folder.
    /// Those finished on an earlier day are done, wherever they were.
    /// With the dawn look, what was ticked today leaves its place for the light. `settling` were ticked or unticked a moment ago and are about to go.
    /// With them is the time that gives them their place in the light.
    /// `isDawn` is what was chosen in Settings, unless the page can't show it.
    public init(_ data: AppData, now: Date, calendar: Calendar, settling: [UUID: Date] = [:], isDawn: Bool? = nil) {
        let isDawn = isDawn ?? (data.look == .dawn)
        func isLit(_ id: UUID, _ isDone: Bool) -> Bool { isDawn && isDone != (settling[id] != nil) }
        let start = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        folders = data.folders.map { FolderSection(folder: $0, items: [], lists: [], dueCount: 0) }
        let places = Dictionary(data.folders.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        for list in data.lists {
            if let place = list.folderID.flatMap({ places[$0] }) { folders[place].lists.append(list) }
            else if isLit(list.id, !list.entries.isEmpty && list.doneCount == list.entries.count) { finishedLists.append(list) }
            else { lists.append(list) }
        }
        for item in data.todos {
            if let completed = item.completedAt, completed < start { done.append(item) }
            else if isLit(item.id, item.isDone) {
                finished.append(item)
                if let place = item.folderID.flatMap({ places[$0] }) { folders[place].finished.append(item) }
            }
            else if let place = item.folderID.flatMap({ places[$0] }) {
                if let due = item.due, due >= tomorrow {
                    folders[place].upcoming.append(item)
                    if !data.todoView.keepsUpcomingInFolders { upcoming.append(item) }
                } else {
                    folders[place].items.append(item)
                    if !item.isDone, item.due != nil { folders[place].dueCount += 1 }
                }
            }
            else if let due = item.due, due >= tomorrow { upcoming.append(item) }
            else { today.append(item) }
        }
        for index in folders.indices {
            folders[index].items.sort(by: Self.order)
            folders[index].upcoming.sort(by: Self.order)
        }
        today.sort(by: Self.order)
        upcoming.sort(by: Self.order)
        func place(_ item: TodoItem) -> (Date, String) { (item.completedAt ?? settling[item.id] ?? .distantPast, item.title) }
        finished.sort { place($0) > place($1) }
        if isDawn {
            thrownAway = data.bin.count {
                if case .todo(let item) = $0.content, let completed = item.completedAt { return completed >= start && completed < tomorrow }
                return false
            }
        }
        done.sort { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    public func has(_ part: TodoPart) -> Bool {
        switch part {
        case .today: !today.isEmpty
        case .folders: !folders.isEmpty
        case .lists: !lists.isEmpty
        case .upcoming: !upcoming.isEmpty
        case .done: !done.isEmpty
        }
    }

    /// Earliest first, then the most important. To-dos without a date come last. Ticking one does not move it.
    private static func order(_ a: TodoItem, _ b: TodoItem) -> Bool {
        let first = a.due ?? .distantFuture, second = b.due ?? .distantFuture
        if first != second { return first < second }
        if a.priority != b.priority { return a.priority > b.priority }
        return a.title.localizedStandardCompare(b.title) == .orderedAscending
    }
}
