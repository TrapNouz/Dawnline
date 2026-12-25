import Foundation

/// A section of the to-do screen that opens and closes.
public struct TodoFolder: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var tint: Tint
    public var isOpen: Bool
    /// Made for a list in Apple's Reminders, and removed again once nothing is left in it.
    public var isFromReminders: Bool
    /// Whether the Upcoming in it is open.
    public var opensUpcoming = false

    public init(id: UUID = UUID(), name: String, symbol: String = "folder.fill", tint: Tint = .blue, isOpen: Bool = true, isFromReminders: Bool = false) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.tint = tint
        self.isOpen = isOpen
        self.isFromReminders = isFromReminders
    }

    /// Written out so that files saved before a value existed still open.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        symbol = try values.decode(String.self, forKey: .symbol)
        tint = try values.decode(Tint.self, forKey: .tint)
        isOpen = try values.decode(Bool.self, forKey: .isOpen)
        isFromReminders = try values.decode(Bool.self, forKey: .isFromReminders)
        // Until 1.6.0 a folder could be set to show its later to-dos all the time. Those stay in sight.
        let showedLater = try decoder.container(keyedBy: OldKeys.self).decodeIfPresent(Bool.self, forKey: .keepsUpcoming)
        opensUpcoming = try values.decodeIfPresent(Bool.self, forKey: .opensUpcoming) ?? showedLater ?? false
    }

    private enum OldKeys: String, CodingKey { case keepsUpcoming }
}

/// A folder with what is in it, ready to show.
public struct FolderSection: Equatable, Identifiable, Sendable {
    public let folder: TodoFolder
    /// For today, late, or without a date.
    public var items: [TodoItem]
    /// For later days. They wait on the page with all the others, unless someone wants them in their folder.
    public var upcoming: [TodoItem] = []
    public var lists: [TodoList]
    /// Done today. They lie in the light at the end of the page, but still belong here.
    public var finished: [TodoItem] = []
    /// Open to-dos that are for today or late.
    public var dueCount: Int
    public var id: UUID { folder.id }
    /// Open to-dos for later days.
    public var upcomingCount: Int { upcoming.count { !$0.isDone } }
    /// Everything else not ticked yet, list items included.
    public var leftCount: Int { items.count { !$0.isDone } + lists.reduce(0) { $0 + $1.entries.count - $1.doneCount } }
    public var isEmpty: Bool { items.isEmpty && upcoming.isEmpty && lists.isEmpty && finished.isEmpty }
}

extension AppData {
    /// Takes a folder away. What was in it either stays on the screen or goes to the bin.
    public mutating func removeFolder(_ id: UUID, throwingAwayContents: Bool, at now: Date) {
        if throwingAwayContents {
            let inside = todos.filter { $0.folderID == id }.map(\.id) + lists.filter { $0.folderID == id }.map(\.id)
            for thing in inside { throwAway(thing, at: now) }
        }
        for index in todos.indices where todos[index].folderID == id { todos[index].folderID = nil }
        for index in lists.indices where lists[index].folderID == id { lists[index].folderID = nil }
        folders.removeAll { $0.id == id }
    }

    /// Whether something says which folder it is in. Without any folder there is nothing to tell apart.
    /// `isAway` is for what lies outside of its folder. That says it even when the tags are switched off.
    public func showsTag(of folder: UUID?, isAway: Bool = false) -> Bool {
        !folders.isEmpty && (todoView.showsTags || isAway && folders.contains { $0.id == folder })
    }

    /// Puts a to-do or a list into a folder. Nil takes it out of all of them.
    public mutating func move(_ id: UUID, to folder: UUID?) {
        guard folder == nil || folders.contains(where: { $0.id == folder }) else { return }
        if let index = todos.firstIndex(where: { $0.id == id }) { todos[index].folderID = folder }
        if let index = lists.firstIndex(where: { $0.id == id }) { lists[index].folderID = folder }
    }

    public mutating func moveFolder(_ id: UUID, by step: Int) {
        guard let index = folders.firstIndex(where: { $0.id == id }), folders.indices.contains(index + step) else { return }
        folders.swapAt(index, index + step)
    }

    /// The folder for a list in Reminders or a heading in a note: one with the same name, or a new one with a fitting icon.
    mutating func folder(named name: String, isFromReminders: Bool = false) -> UUID? {
        guard !name.isEmpty else { return nil }
        if let known = folders.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return known.id }
        let tints: [Tint] = [.blue, .orange, .green, .violet, .pink]
        let folder = TodoFolder(name: name, symbol: IconCatalog.match(name) ?? "folder.fill", tint: tints[folders.count % tints.count],
                                isOpen: !isFromReminders, isFromReminders: isFromReminders)
        folders.append(folder)
        return folder.id
    }

    mutating func removeEmptyReminderFolders() {
        let used = Set(todos.compactMap(\.folderID) + lists.compactMap(\.folderID))
        folders.removeAll { $0.isFromReminders && !used.contains($0.id) }
    }
}

/// How far a page scrolls when something on it opens.
public enum Unfolding {
    /// The new scroll position, or nil when everything can be seen already. `top` and `bottom` are places on the page, `visible` is how much of it fits.
    /// Goes just far enough to show the end. Something long stops with its title in the upper third, so what was above it stays in sight.
    public static func scroll(top: Double, bottom: Double, from now: Double, visible: Double) -> Double? {
        let target = min(bottom + 20, top + visible * 0.7) - visible
        return target > now + 1 ? target : nil
    }
}
