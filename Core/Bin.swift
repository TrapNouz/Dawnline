import Foundation

/// A deleted to-do or list that can still be brought back.
public struct BinItem: Identifiable, Codable, Equatable, Sendable {
    public enum Content: Codable, Equatable, Sendable {
        case todo(TodoItem)
        case list(TodoList)
    }

    public let content: Content
    public let deletedAt: Date

    public var id: UUID {
        switch content {
        case .todo(let item): item.id
        case .list(let list): list.id
        }
    }
    /// A to-do that was ticked before it came here.
    public var isDone: Bool {
        if case .todo(let item) = content { item.isDone } else { false }
    }
    public var title: String {
        switch content {
        case .todo(let item): item.title
        case .list(let list): list.name
        }
    }
    public var symbol: String {
        switch content {
        case .todo(let item): item.symbol
        case .list(let list): list.symbol
        }
    }
    public var tint: Tint {
        switch content {
        case .todo(let item): item.tint
        case .list(let list): list.tint
        }
    }
}

public struct BinSettings: Codable, Equatable, Sendable {
    public static let choices: [Int?] = [nil, 1, 7, 30, 90]

    /// Days until something in the bin is deleted forever. Nil keeps it until the bin is emptied by hand.
    public var keepDays: Int? = 30
    /// Ticked to-dos go to the bin as well.
    public var takesFinished = false
    public init() {}
}

extension AppData {
    public mutating func throwAway(_ id: UUID, at now: Date) {
        if let index = todos.firstIndex(where: { $0.id == id }) {
            bin.insert(BinItem(content: .todo(todos.remove(at: index)), deletedAt: now), at: 0)
        } else if let index = lists.firstIndex(where: { $0.id == id }) {
            bin.insert(BinItem(content: .list(lists.remove(at: index)), deletedAt: now), at: 0)
        }
    }

    /// Puts something back where it came from. A to-do from Reminders comes back without its link, because its reminder is gone.
    public mutating func restore(_ id: UUID) {
        guard let index = bin.firstIndex(where: { $0.id == id }) else { return }
        switch bin.remove(at: index).content {
        case .todo(var item):
            item.reminderID = nil
            if !folders.contains(where: { $0.id == item.folderID }) { item.folderID = nil }
            todos.append(item)
        case .list(var list):
            if !folders.contains(where: { $0.id == list.folderID }) { list.folderID = nil }
            lists.append(list)
        }
    }

    /// Adds a to-do or changes the one it was. One that went to the bin while its editor was open comes back, and is not in both places.
    public mutating func save(_ item: TodoItem) {
        bin.removeAll { $0.id == item.id }
        guard let index = todos.firstIndex(where: { $0.id == item.id }) else { return todos.append(item) }
        // It may have got its line in the vault while the editor was open.
        let line = todos[index].vaultID
        todos[index] = item
        todos[index].vaultID = line
    }

    public mutating func save(_ list: TodoList) {
        bin.removeAll { $0.id == list.id }
        guard let index = lists.firstIndex(where: { $0.id == list.id }) else { return lists.append(list) }
        let line = lists[index].vaultID
        lists[index] = list
        lists[index].vaultID = line
    }

    public mutating func deleteForever(_ id: UUID) { bin.removeAll { $0.id == id } }
    public mutating func emptyBin() { bin = [] }

    /// When an item will be deleted forever, or nil when it stays.
    public func binDeadline(_ item: BinItem, calendar: Calendar) -> Date? {
        binSettings.keepDays.flatMap { calendar.date(byAdding: .day, value: $0, to: item.deletedAt) }
    }

    /// The items a new setting would delete right away.
    public func expired(keepDays: Int?, now: Date, calendar: Calendar) -> [BinItem] {
        guard let keepDays else { return [] }
        return bin.filter { (calendar.date(byAdding: .day, value: keepDays, to: $0.deletedAt) ?? .distantFuture) <= now }
    }

    mutating func emptyExpired(now: Date, calendar: Calendar) -> Bool {
        let gone = Set(expired(keepDays: binSettings.keepDays, now: now, calendar: calendar).map(\.id))
        bin.removeAll { gone.contains($0.id) }
        return !gone.isEmpty
    }
}
