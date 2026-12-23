import Foundation

/// A reminder as Apple's Reminders app has it.
public struct RemoteReminder: Equatable, Sendable {
    public var id: String
    public var listName: String
    public var title: String
    public var notes: String
    public var due: Date?
    public var hasTime: Bool
    public var reminds: Bool
    public var repeats: Repeat
    public var priority: Priority
    public var completedAt: Date?

    public init(id: String, listName: String, title: String, notes: String = "", due: Date? = nil, hasTime: Bool = false,
                reminds: Bool = false, repeats: Repeat = .never, priority: Priority = .none, completedAt: Date? = nil) {
        self.id = id
        self.listName = listName
        self.title = title
        self.notes = notes
        self.due = due
        self.hasTime = hasTime
        self.reminds = reminds
        self.repeats = repeats
        self.priority = priority
        self.completedAt = completedAt
    }
}

public struct ReminderSettings: Codable, Equatable, Sendable {
    public var isOn = false
    /// Lists in Reminders that should not show up here.
    public var hiddenLists: Set<String> = []
    public init() {}
}

extension AppData {
    /// The reminders that already have a to-do here.
    public var linkedReminders: [String] { todos.compactMap(\.reminderID) }

    /// Takes over what Reminders has. Reminders is always right: changes made here are sent there first.
    /// Icons and colours exist only here, so they stay.
    public mutating func merge(_ remote: [RemoteReminder]) {
        let byID = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let known = Set(linkedReminders)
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
