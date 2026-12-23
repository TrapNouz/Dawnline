import Foundation

/// A reminder as Apple's Reminders app has it.
public struct RemoteReminder: Equatable, Sendable {
    public var id: String
    /// Lists can share a name, so they are told apart by this.
    public var listID: String
    public var listName: String
    public var title: String
    public var notes: String
    public var due: Date?
    public var hasTime: Bool
    public var reminds: Bool
    public var repeats: Repeat
    public var priority: Priority
    public var completedAt: Date?
    /// What it does that Dawnline can't.
    public var extras: Set<Extra>

    public enum Extra: String, CaseIterable, Sendable {
        /// It repeats in a way Dawnline has no name for, such as every two weeks.
        case repeats
        /// It rings at a place.
        case place
    }

    public init(id: String, listID: String? = nil, listName: String, title: String, notes: String = "", due: Date? = nil, hasTime: Bool = false,
                reminds: Bool = false, repeats: Repeat = .never, priority: Priority = .none, completedAt: Date? = nil, extras: Set<Extra> = []) {
        self.id = id
        self.listID = listID ?? listName
        self.listName = listName
        self.title = title
        self.notes = notes
        self.due = due
        self.hasTime = hasTime
        self.reminds = reminds
        self.repeats = repeats
        self.priority = priority
        self.completedAt = completedAt
        self.extras = extras
    }
}

public struct ReminderSettings: Codable, Equatable, Sendable {
    public var isOn = false
    /// Lists in Reminders that should not show up here.
    public var hiddenLists: Set<String> = []
    /// Every reminder that was copied. Copying again leaves these out, also when their copy is long done and gone.
    public var copied: Set<String> = []
    public init() {}

    /// Written out so that files saved before a value existed still open.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        hiddenLists = try values.decodeIfPresent(Set<String>.self, forKey: .hiddenLists) ?? []
        copied = try values.decodeIfPresent(Set<String>.self, forKey: .copied) ?? []
    }
}

extension AppData {
    /// The reminders that already have a to-do here.
    public var linkedReminders: [String] { todos.compactMap(\.reminderID) }

    /// Takes over what Reminders has. Reminders is always right: changes made here are sent there first.
    /// Icons and colours exist only here, so they stay.
    public mutating func merge(_ remote: [RemoteReminder]) {
        let byID = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // A copy is a to-do of its own. Its reminder would show the same thing twice.
        let copies = todos + bin.compactMap { if case .todo(let item) = $0.content { item } else { nil } }
        let known = Set(linkedReminders + copies.compactMap(\.copiedFrom))
        todos.removeAll { item in item.reminderID.map { byID[$0] == nil } ?? false }
        for index in todos.indices {
            guard let id = todos[index].reminderID, let reminder = byID[id] else { continue }
            if todos[index].listName != reminder.listName { todos[index].folderID = folder(named: reminder.listName, isFromReminders: true) }
            todos[index].update(from: reminder)
        }
        for reminder in remote where !known.contains(reminder.id) && reminder.completedAt == nil {
            var item = TodoItem(title: reminder.title, symbol: IconCatalog.match(reminder.title) ?? "bell.fill")
            item.reminderID = reminder.id
            item.folderID = folder(named: reminder.listName, isFromReminders: true)
            item.update(from: reminder)
            todos.append(item)
        }
        removeEmptyReminderFolders()
    }

    /// Which of these copying would bring in.
    public func newToCopy(_ remote: [RemoteReminder]) -> [RemoteReminder] {
        let linked = Set(linkedReminders)
        return remote.filter { $0.completedAt == nil && (linked.contains($0.id) || !reminders.copied.contains($0.id)) }
    }

    /// Makes reminders into to-dos of Dawnline's own, and turns the connection off. Nothing changes in Reminders.
    /// To-dos that are connected already keep their icon, colour and folder. Returns what came in.
    @discardableResult
    public mutating func copyReminders(_ remote: [RemoteReminder]) -> [RemoteReminder] {
        let new = newToCopy(remote)
        let wanted = Set(linkedReminders + new.map(\.id))
        // Takes over the latest state, and drops connected to-dos from lists that were not chosen.
        merge(remote.filter { wanted.contains($0.id) })
        for index in todos.indices {
            guard let id = todos[index].reminderID else { continue }
            todos[index].becomeOwn()
            reminders.copied.insert(id)
        }
        let used = Set(todos.compactMap(\.folderID))
        for index in folders.indices where used.contains(folders[index].id) { folders[index].isFromReminders = false }
        reminders.isOn = false
        removeEmptyReminderFolders()
        return new
    }

    /// Turning the connection off takes the reminders out of Dawnline. They stay in Reminders.
    public mutating func disconnectReminders() {
        reminders.isOn = false
        todos.removeAll { $0.reminderID != nil }
        removeEmptyReminderFolders()
    }

    /// What has to be sent to Reminders after a change made here.
    public func reminderChanges(since old: AppData) -> [ReminderChange] {
        guard old.reminders.isOn, reminders.isOn else { return [] }
        let current = Dictionary(todos.compactMap { item in item.reminderID.map { ($0, item) } }, uniquingKeysWith: { first, _ in first })
        return old.todos.compactMap { before in
            guard let id = before.reminderID else { return nil }
            guard let after = current[id] else { return .delete(id: id) }
            return before.differsInReminders(from: after) ? .update(old: before, new: after) : nil
        }
    }
}

public enum ReminderChange: Equatable, Sendable {
    /// Holds both versions, so only what really changed is written.
    case update(old: TodoItem, new: TodoItem)
    case delete(id: String)
}

private extension TodoItem {
    /// Icon, colour and folder exist only here.
    func differsInReminders(from other: TodoItem) -> Bool {
        title != other.title || notes != other.notes || due != other.due || hasTime != other.hasTime || reminds != other.reminds
            || repeats != other.repeats || priority != other.priority || isDone != other.isDone
    }
}
