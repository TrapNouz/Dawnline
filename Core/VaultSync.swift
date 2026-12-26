import Foundation

/// The connection to someone's Obsidian vault, a folder of Markdown notes.
public struct VaultLink: Codable, Equatable, Sendable {
    public private(set) var id = UUID()
    /// iOS's permission to open the folder again after a restart.
    public var bookmark: Data
    public var name: String
    /// Where the vault is inside the folder that was picked. Empty when it is that folder.
    public let subfolder: String
    /// Where the two notes are inside the vault.
    public var path: String
    /// Both notes exactly as they were last seen. Comparing with these tells who changed what.
    public var lastTasks: String?
    public var lastRoutine: String?
    /// Headings that were folders here. Any other heading is the writer's own.
    var lastFolders: [String] = []
    /// The headings of profiles and further routines then. Optional, so links saved before profiles existed still open.
    var lastProfiles: [String: UUID]?

    public init(bookmark: Data, name: String, subfolder: String = "", path: String = VaultSync.folder) {
        self.bookmark = bookmark
        self.name = name
        self.subfolder = subfolder
        self.path = path
    }
}

/// Brings Dawnline and its two notes in the vault together.
///
/// Each function takes the note as it is now and as it was last seen, updates the data with what changed in Obsidian,
/// and returns the note with what changed here. When both sides changed the same detail, the note wins.
/// Lines are changed one by one: everything else in the note stays as it was written.
public enum VaultSync {
    public static let folder = "Dawnline"
    public static let tasksNote = "Tasks.md"
    public static let routineNote = "Routine.md"

    static let newTasks = """
    # Tasks

    %% Dawnline keeps this note in sync. Add a task as "- [ ] Name", and a folder as "## Name". The ^codes tell tasks apart, so leave them. %%

    """
    static let newRoutine = """
    # Routine

    %% Dawnline keeps this note in sync. Add a task as "- Name (5 min)" or "- Name (5 min, Mon Wed Fri)". The ^codes tell tasks apart, so leave them. %%

    """

    /// A missing or blank note never means "delete everything". It is written again instead.
    private static func isMissing(_ file: String?) -> Bool { file?.allSatisfy(\.isWhitespace) ?? true }

    private static func newID(avoiding used: inout Set<String>) -> String {
        while true {
            let id = "dl-" + UUID().uuidString.lowercased().prefix(6)
            if used.insert(id).inserted { return id }
        }
    }

    private static func pick<Value: Equatable>(_ base: Value, _ disk: Value, _ local: Value) -> Value { base == disk ? local : disk }

    /// A note that does not exist is nil. `others` are versions iCloud kept because two devices changed the note at once.
    public struct Notes: Equatable, Sendable {
        public var tasks: String?
        public var routine: String?
        public var otherTasks: [String] = []
        public var otherRoutines: [String] = []

        public init(tasks: String? = nil, routine: String? = nil) {
            self.tasks = tasks
            self.routine = routine
        }
    }

    /// Merges both notes into the data and returns them as they should be saved.
    ///
    /// Use the changed data only once the notes are saved. Otherwise keep the data from before and try again.
    public static func merge(_ notes: Notes, into data: inout AppData, now: Date, calendar: Calendar) -> Notes {
        // With two versions nobody knows what was there before, so everything in either of them counts and nothing counts as deleted.
        func isUnknown(_ version: String, _ last: String?) -> Bool { !isMissing(version) && version != last }
        var lastTasks = data.vault?.lastTasks, lastRoutine = data.vault?.lastRoutine
        if !notes.otherTasks.isEmpty, let current = notes.tasks {
            for version in notes.otherTasks + [current] where isUnknown(version, lastTasks) { _ = tasks(file: version, last: nil, data: &data, now: now, calendar: calendar) }
            lastTasks = current
        }
        if !notes.otherRoutines.isEmpty, let current = notes.routine {
            for version in notes.otherRoutines + [current] where isUnknown(version, lastRoutine) { _ = routine(file: version, last: nil, data: &data) }
            lastRoutine = current
        }
        let newTasks = tasks(file: notes.tasks, last: lastTasks, data: &data, now: now, calendar: calendar)
        let newRoutine = routine(file: notes.routine, last: lastRoutine, data: &data)
        data.vault?.lastTasks = newTasks
        data.vault?.lastFolders = data.folders.map(\.name.oneLine)
        data.vault?.lastRoutine = newRoutine
        let headings = data.headings
        data.vault?.lastProfiles = headings.isEmpty ? nil : Dictionary(headings.map { ($0.name, $0.id) }, uniquingKeysWith: { first, _ in first })
        return Notes(tasks: newTasks, routine: newRoutine)
    }

    // MARK: To-dos and lists

    static func tasks(file: String?, last: String?, data: inout AppData, now: Date, calendar: Calendar) -> String {
        let isNew = isMissing(file)
        var note = VaultNote(isNew ? newTasks : file ?? "")
        let base = VaultNote(isNew ? "" : last ?? "")
        let days = Days(calendar: calendar)
        dropCopiedIDs(&data)
        renameFolders(note: &note, base: base, data: &data)

        let baseTodos = todos(in: base), baseLists = lists(in: base)
        let onDisk = note.ids
        var used = onDisk.union(base.ids).union(data.todos.compactMap(\.vaultID)).union(data.lists.compactMap(\.vaultID))
        /// Not in the note, and never was: free to be matched with a line that looks the same.
        func isFree(_ id: String?) -> Bool { id.map { !onDisk.contains($0) && !base.ids.contains($0) } ?? true }

        var kept: [VaultNote.Element] = []
        var moved: [(block: VaultNote.Block, folder: String?)] = []
        var visited = Set<UUID>()
        func keep(_ block: VaultNote.Block, from old: String?, to new: String?) {
            if old == new || (old != nil && new != nil && old!.isSameName(as: new!)) { kept.append(.block(block)) } else { moved.append((block, new)) }
        }

        let sections = note.sections
        let openRepeats = Set(note.elements.compactMap { element -> String? in
            guard case .block(let block) = element, let line = TaskLine(block.head), !line.isDone, let rule = line.repeatText else { return nil }
            return line.title + "\n" + rule
        })

        for (index, element) in note.elements.enumerated() {
            guard case .block(var block) = element else {
                kept.append(element)
                continue
            }
            let section = sections[index]

            if var line = TaskLine(block.head) {
                if line.isDone, let rule = line.repeatText, openRepeats.contains(line.title + "\n" + rule) { line.stopRepeating() }
                let disk = TodoFields(line: line, children: block.children, folder: section)
                let before = block.id.flatMap { baseTodos[$0] }
                var place = block.id.flatMap { id in data.todos.firstIndex { $0.vaultID == id } }
                if place == nil, let before {
                    // Deleted here. If it was changed in Obsidian since, that change counts more.
                    if before == disk { continue }
                    if let thrown = data.bin.first(where: { $0.vaultID == block.id }), case .todo = thrown.content {
                        data.restore(thrown.id)
                        place = data.todos.firstIndex { $0.id == thrown.id }
                    }
                }
                if place == nil {
                    place = data.todos.firstIndex { item in
                        guard item.reminderID == nil, !visited.contains(item.id), isFree(item.vaultID) else { return false }
                        let fields = TodoFields(item: item, folder: nil, days: days)
                        return fields.title == disk.title && fields.date == disk.date && fields.isDone == disk.isDone
                    }
                }
                let isImport = place == nil
                if isImport { data.todos.append(TodoItem(title: disk.title, symbol: IconCatalog.match(disk.title) ?? "checkmark.circle.fill")) }
                let i = place ?? data.todos.count - 1
                let id = block.id ?? data.todos[i].vaultID ?? newID(avoiding: &used)
                data.todos[i].vaultID = id
                block.id = id
                visited.insert(data.todos[i].id)

                let local = TodoFields(item: data.todos[i], folder: data.folderName(data.todos[i].folderID), days: days)
                let merged = before.map { disk.merged(base: $0, local: local) } ?? disk
                if merged != local { merged.apply(to: i, in: &data, was: local, line: line, days: days, now: now) }
                if merged != disk {
                    merged.write(to: &line, was: disk, today: days.day(data.todos[i].completedAt ?? now))
                    block.head = line.head
                    if merged.notes != disk.notes { block.children = TodoFields.children(merged.notes) }
                }
                keep(block, from: section, to: merged.folder)
            } else if let disk = ListFields(block, folder: section) {
                let before = block.id.flatMap { baseLists[$0] }
                var place = block.id.flatMap { id in data.lists.firstIndex { $0.vaultID == id } }
                if place == nil, let before {
                    if before == disk { continue }
                    if let thrown = data.bin.first(where: { $0.vaultID == block.id }), case .list = thrown.content {
                        data.restore(thrown.id)
                        place = data.lists.firstIndex { $0.id == thrown.id }
                    }
                }
                place = place ?? data.lists.firstIndex { !visited.contains($0.id) && isFree($0.vaultID) && $0.name == disk.name }
                if place == nil { data.lists.append(TodoList(name: disk.name, symbol: IconCatalog.match(disk.name) ?? "checklist")) }
                let i = place ?? data.lists.count - 1
                let id = block.id ?? data.lists[i].vaultID ?? newID(avoiding: &used)
                data.lists[i].vaultID = id
                block.id = id
                visited.insert(data.lists[i].id)

                let localFolder = data.folderName(data.lists[i].folderID)
                let name = before.map { pick($0.name, disk.name, data.lists[i].name.oneLine) } ?? disk.name
                let folder = before.map { pick($0.folder, disk.folder, localFolder) } ?? disk.folder
                if name != data.lists[i].name.oneLine { data.lists[i].name = name }
                if folder != localFolder { data.lists[i].folderID = folder.flatMap { data.folder(named: $0) } }
                if name != disk.name { block.head = disk.marker + " " + name }
                ListFields.mergeEntries(children: &block.children, base: before?.entries ?? [], list: &data.lists[i], today: days.day(now))
                keep(block, from: section, to: folder)
            } else {
                kept.append(element)
            }
        }
        note.elements = kept
        for (block, folder) in moved { note.insert(block, inFolder: folder) }

        // What Dawnline has and the note does not: deleted in Obsidian, or new here.
        for item in data.todos where item.reminderID == nil && !visited.contains(item.id) {
            let fields = TodoFields(item: item, folder: data.folderName(item.folderID), days: days)
            if let id = item.vaultID, let before = baseTodos[id], before == fields {
                data.throwAway(item.id, at: now)
                continue
            }
            // Old finished ones would only clutter the note.
            if item.vaultID == nil, item.isDone { continue }
            let id = item.vaultID ?? newID(avoiding: &used)
            if let i = data.todos.firstIndex(where: { $0.id == item.id }) { data.todos[i].vaultID = id }
            var line = TaskLine(title: fields.title)
            fields.write(to: &line, was: TodoFields(line: line, children: [], folder: nil), today: days.day(item.completedAt ?? now))
            note.insert(.init(head: line.head, children: TodoFields.children(fields.notes), id: id), inFolder: fields.folder)
        }
        for list in data.lists where !visited.contains(list.id) {
            let fields = ListFields(list, folder: data.folderName(list.folderID))
            if let id = list.vaultID, let before = baseLists[id], before == fields {
                data.throwAway(list.id, at: now)
                continue
            }
            let id = list.vaultID ?? newID(avoiding: &used)
            if let i = data.lists.firstIndex(where: { $0.id == list.id }) { data.lists[i].vaultID = id }
            note.insert(.init(head: "- " + fields.name, children: fields.entries.map { "\t" + $0.line }, id: id), inFolder: fields.folder)
        }

        for name in data.vault?.lastFolders ?? [] where !data.folders.contains(where: { $0.name.isSameName(as: name) }) { note.removeHeadingIfEmpty(name) }
        return note.text
    }

    /// Two to-dos can't be the same line. Happens when one came back from the bin after its line was read again.
    private static func dropCopiedIDs(_ data: inout AppData) {
        var seen = Set<String>()
        for i in data.todos.indices { if let id = data.todos[i].vaultID, !seen.insert(id).inserted { data.todos[i].vaultID = nil } }
        for i in data.lists.indices { if let id = data.lists[i].vaultID, !seen.insert(id).inserted { data.lists[i].vaultID = nil } }
        for i in data.tasks.indices { if let id = data.tasks[i].vaultID, !seen.insert(id).inserted { data.tasks[i].vaultID = nil } }
    }

    private static func todos(in note: VaultNote) -> [String: TodoFields] {
        let sections = note.sections
        var found: [String: TodoFields] = [:]
        for (index, element) in note.elements.enumerated() {
            if case .block(let block) = element, let id = block.id, let line = TaskLine(block.head) {
                found[id] = TodoFields(line: line, children: block.children, folder: sections[index])
            }
        }
        return found
    }

    private static func lists(in note: VaultNote) -> [String: ListFields] {
        let sections = note.sections
        var found: [String: ListFields] = [:]
        for (index, element) in note.elements.enumerated() {
            if case .block(let block) = element, let id = block.id, TaskLine(block.head) == nil, let list = ListFields(block, folder: sections[index]) { found[id] = list }
        }
        return found
    }

    /// A renamed folder is one change, not a new folder and a lot of moves.
    private static func renameFolders(note: inout VaultNote, base: VaultNote, data: inout AppData) {
        func folders(_ note: VaultNote) -> [String: String?] {
            let sections = note.sections
            return Dictionary(note.elements.enumerated().compactMap { index, element in
                if case .block(let block) = element, let id = block.id { (id, sections[index]) } else { nil }
            }, uniquingKeysWith: { first, _ in first })
        }
        let before = folders(base), now = folders(note)
        for old in Set(before.values.compactMap { $0 }) {
            let ids = before.filter { $0.value == old }.map(\.key)
            let local = data.folders.firstIndex { $0.name.isSameName(as: old) }
            if note.headingIndex(old) == nil, let local {
                let names = Set(ids.compactMap { now[$0] })
                if names.count == 1, let new = names.first ?? nil, !data.folders.contains(where: { $0.name.isSameName(as: new) }) {
                    if data.folders[local].symbol == IconCatalog.match(old) ?? "folder.fill" { data.folders[local].symbol = IconCatalog.match(new) ?? "folder.fill" }
                    data.folders[local].name = new
                }
            } else if let heading = note.headingIndex(old), local == nil {
                let places = data.todos.filter { $0.vaultID.map(ids.contains) ?? false }.map(\.folderID) + data.lists.filter { $0.vaultID.map(ids.contains) ?? false }.map(\.folderID)
                let names = Set(places.map { data.folderName($0) })
                if names.count == 1, let new = names.first ?? nil, note.headingIndex(new) == nil { note.elements[heading] = .text("## \(new)") }
            }
        }
    }

    // MARK: Routine

    static func routine(file: String?, last: String?, data: inout AppData) -> String {
        let isNew = isMissing(file)
        var note = VaultNote(isNew ? newRoutine : file ?? "")
        let base = VaultNote(isNew ? "" : last ?? "")
        dropCopiedIDs(&data)
        let lastProfiles = data.vault?.lastProfiles ?? [:]
        renameProfiles(note: &note, base: base, last: lastProfiles, data: &data)
        /// Only a heading with the name of a profile or a further routine is one. Any other is the writer's own. One deleted here is still recognised.
        func profile(_ heading: String?) -> UUID? {
            guard let heading else { return nil }
            return data.headings.first { $0.name.isSameName(as: heading) }?.id
                ?? lastProfiles.first { last in last.key.isSameName(as: heading) && !data.headings.contains { $0.id == last.value } }?.value
        }
        let onDisk = note.ids
        var used = onDisk.union(base.ids).union(data.tasks.compactMap(\.vaultID))
        var before: [String: RoutineFields] = [:], baseOrder: [String] = []
        let baseSections = base.sections, sections = note.sections
        for (index, element) in base.elements.enumerated() {
            if case .block(let block) = element, let id = block.id, let line = RoutineLine(block.head) {
                let heading = baseSections[index]
                let old = heading.flatMap { heading in lastProfiles.first { $0.key.isSameName(as: heading) }?.value }
                before[id] = RoutineFields(line, profile: old)
                baseOrder.append(id)
            }
        }

        var kept: [VaultNote.Element] = []
        var diskOrder: [String] = []
        /// The profile whose heading each line is under.
        var written: [String: UUID?] = [:]
        for (index, element) in note.elements.enumerated() {
            guard case .block(var block) = element, var line = RoutineLine(block.head) else {
                kept.append(element)
                continue
            }
            let disk = RoutineFields(line, profile: profile(sections[index]))
            let old = block.id.flatMap { before[$0] }
            var place = block.id.flatMap { id in data.tasks.firstIndex { $0.vaultID == id } }
            if place == nil, let old, old == disk { continue }
            place = place ?? data.tasks.firstIndex { task in
                (task.vaultID.map { !onDisk.contains($0) && before[$0] == nil } ?? true) && task.name.oneLine == disk.name && task.profileID == disk.profile
            }
            if place == nil {
                var new = RoutineTask(name: disk.name, symbol: IconCatalog.match(disk.name) ?? "sun.max.fill", minutes: max(1, disk.length / 60))
                new.length = disk.length
                new.cooldown = data.cooldownForNewTask(in: disk.profile ?? RoutineProfile.mainID)
                data.tasks.append(new)
            }
            let i = place ?? data.tasks.count - 1
            let id = block.id ?? data.tasks[i].vaultID ?? newID(avoiding: &used)
            data.tasks[i].vaultID = id
            block.id = id
            diskOrder.append(id)
            written[id] = disk.profile

            let local = RoutineFields(data.tasks[i])
            let merged = old.map { disk.merged(base: $0, local: local) } ?? disk
            if merged != local {
                merged.apply(to: &data.tasks[i], was: local)
                if !data.headings.contains(where: { $0.id == merged.profile }) { data.tasks[i].profileID = nil }
            }
            if merged != disk {
                merged.write(to: &line)
                if line.head != RoutineLine(block.head)?.head { block.head = line.head }
            }
            kept.append(.block(block))
        }

        // Deleted in Obsidian, unless it was changed here since.
        data.tasks.removeAll { task in
            guard let id = task.vaultID, !diskOrder.contains(id), let old = before[id] else { return false }
            return old == RoutineFields(task)
        }
        var blocks: [String: VaultNote.Block] = [:]
        for case .block(let block) in kept { if let id = block.id, diskOrder.contains(id) { blocks[id] = block } }
        for i in data.tasks.indices {
            let id = data.tasks[i].vaultID ?? newID(avoiding: &used)
            data.tasks[i].vaultID = id
            if blocks[id] == nil {
                var line = RoutineLine(name: "")
                RoutineFields(data.tasks[i]).write(to: &line)
                blocks[id] = .init(head: line.head, id: id)
            }
        }

        // Each routine has its own part of the note, and so its own order.
        let place = Dictionary(data.tasks.compactMap { task in task.vaultID.map { ($0, task.profileID) } }, uniquingKeysWith: { first, _ in first })
        note.elements = kept.filter { element in
            guard case .block(let block) = element, let id = block.id, let old = written[id], let new = place[id] else { return true }
            return old == new
        }
        for profile in [nil] + data.headings.map({ Optional($0.id) }) {
            // The side that changed the order decides it. New tasks go right after the one they followed, on either side.
            let onDisk = diskOrder.filter { place[$0] == .some(profile) && written[$0] == .some(profile) }
            let inBase = baseOrder.filter { before[$0]?.profile == profile }
            let local = data.tasks.filter { $0.profileID == profile }.compactMap(\.vaultID)
            let wasMoved = onDisk.filter(inBase.contains) != inBase.filter(onDisk.contains)
            let order = wasMoved || inBase.isEmpty ? merge(onDisk, with: local) : merge(local.filter { inBase.contains($0) || !onDisk.contains($0) }, with: onDisk)

            var waiting = order[...]
            note.elements = note.elements.map { element in
                guard case .block(let block) = element, let id = block.id, onDisk.contains(id), let next = waiting.popFirst(), let moved = blocks[next] else { return element }
                return .block(moved)
            }
            for id in waiting { if let block = blocks[id] { note.insert(block, inFolder: data.headings.first { $0.id == profile }?.name) } }
        }
        // As it stands in the note now, so that the next sync finds nothing to move.
        var rank: [String: Int] = [:]
        for case .block(let block) in note.elements { if let id = block.id { rank[id] = rank.count } }
        data.tasks.sort { (rank[$0.vaultID ?? ""] ?? 0) < (rank[$1.vaultID ?? ""] ?? 0) }
        for (name, id) in lastProfiles where !data.headings.contains(where: { $0.id == id }) { note.removeHeadingIfEmpty(name) }
        return note.text
    }

    /// A heading and its profile or routine keep the same name, whichever side renames it.
    private static func renameProfiles(note: inout VaultNote, base: VaultNote, last: [String: UUID], data: inout AppData) {
        let before = base.sections, now = note.sections
        // Profiles first: their name is part of the headings of their other routines.
        let isProfile = Set(data.profiles.map(\.id)), old = last.sorted { (isProfile.contains($0.value) ? 0 : 1, $0.key) < (isProfile.contains($1.value) ? 0 : 1, $1.key) }
        for (old, id) in old {
            func name() -> String? { data.headings.first { $0.id == id }?.name }
            guard let current = name() else { continue }
            if let heading = note.headingIndex(old) {
                if current != old, note.headingIndex(current).map({ $0 == heading }) ?? true { note.elements[heading] = .text("## \(current)") }
                continue
            }
            let ids = Set(base.elements.enumerated().compactMap { index, element -> String? in
                guard case .block(let block) = element, before[index]?.isSameName(as: old) ?? false else { return nil }
                return block.id
            })
            let names = Set(note.elements.enumerated().compactMap { index, element -> String?? in
                guard case .block(let block) = element, let id = block.id, ids.contains(id) else { return nil }
                return .some(now[index])
            })
            guard names.count == 1, let new = names.first ?? nil, !data.headings.contains(where: { $0.name.isSameName(as: new) }) else { continue }
            data.rename(id, toHeading: new)
            // "Evening" under the profile Work is written as "Work: Evening".
            if let name = name(), name != new, let heading = note.headingIndex(new) { note.elements[heading] = .text("## \(name)") }
        }
    }

    private static func merge(_ main: [String], with other: [String]) -> [String] {
        var result = main
        for (index, id) in other.enumerated() where !result.contains(id) {
            let place = index == 0 ? 0 : (result.firstIndex(of: other[index - 1]).map { $0 + 1 } ?? result.count)
            result.insert(id, at: place)
        }
        return result
    }
}

// MARK: What is compared

/// Days and times as they are written in a note.
struct Days {
    private let calendar: Calendar
    init(calendar: Calendar) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        self.calendar = gregorian
    }

    func day(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func time(_ date: Date) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    func date(_ day: String, _ time: String?) -> Date? {
        let d = day.split(separator: "-").compactMap { Int($0) }, t = (time ?? "00:00").split(separator: ":").compactMap { Int($0) }
        guard d.count == 3, t.count == 2 else { return nil }
        return calendar.date(from: DateComponents(year: d[0], month: d[1], day: d[2], hour: t[0], minute: t[1]))
    }
}

/// The parts of a to-do both sides know. Icon, colour and "remind me" exist only in Dawnline.
private struct TodoFields: Equatable {
    var title: String
    var notes: String
    var isDone: Bool
    var date: String?
    var time: String?
    var repeats: Repeat
    var priority: Priority
    var folder: String?

    init(item: TodoItem, folder: String?, days: Days) {
        title = item.title.oneLine
        notes = Self.tidy(item.notes).withoutOpenComment
        isDone = item.isDone
        date = item.due.map(days.day)
        time = item.hasTime ? item.due.map(days.time) : nil
        repeats = item.repeats
        priority = item.priority
        self.folder = folder
    }

    init(line: TaskLine, children: [String], folder: String?) {
        title = line.title
        let indent = children.first { !$0.allSatisfy(\.isWhitespace) }?.prefix { $0 == " " || $0 == "\t" } ?? ""
        notes = Self.tidy(children.map { $0.hasPrefix(indent) ? String($0.dropFirst(indent.count)) : $0 }.joined(separator: "\n"))
        isDone = line.isDone
        date = line.date
        time = line.time
        repeats = line.repeats
        priority = line.priority
        self.folder = folder
    }

    private static func tidy(_ notes: String) -> String {
        notes.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").map { $0.trimmingTrailingSpace() }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func children(_ notes: String) -> [String] { notes.isEmpty ? [] : notes.components(separatedBy: "\n").map { $0.isEmpty ? "" : "\t" + $0 } }

    func merged(base: TodoFields, local: TodoFields) -> TodoFields {
        func pick<Value: Equatable>(_ field: KeyPath<TodoFields, Value>) -> Value { base[keyPath: field] == self[keyPath: field] ? local[keyPath: field] : self[keyPath: field] }
        var result = self
        result.title = pick(\.title)
        result.notes = pick(\.notes)
        result.isDone = pick(\.isDone)
        // A day and its time belong together.
        if base.date == date, base.time == time { (result.date, result.time) = (local.date, local.time) }
        result.repeats = pick(\.repeats)
        if result.date == nil { result.repeats = .never }
        result.priority = pick(\.priority)
        result.folder = pick(\.folder)
        return result
    }

    func apply(to index: Int, in data: inout AppData, was local: TodoFields, line: TaskLine, days: Days, now: Date) {
        if title != local.title { data.todos[index].title = title }
        if notes != local.notes { data.todos[index].notes = notes }
        if priority != local.priority { data.todos[index].priority = priority }
        if date != local.date || time != local.time || repeats != local.repeats {
            data.todos[index].schedule(due: date.flatMap { days.date($0, time) }, hasTime: time != nil, repeats: repeats)
            if time != nil, local.time == nil { data.todos[index].reminds = true }
        }
        if isDone != local.isDone {
            let day = line.doneDate.flatMap { $0 == days.day(now) ? nil : days.date($0, "12:00") }
            data.todos[index].setDone(isDone, at: day ?? now)
        }
        if folder != local.folder { data.todos[index].folderID = folder.flatMap { data.folder(named: $0) } }
    }

    func write(to line: inout TaskLine, was disk: TodoFields, today: String) {
        if title != disk.title { line.title = title }
        if date != disk.date || time != disk.time { line.setDue(date: date, time: time) }
        if repeats != disk.repeats { line.setRepeats(repeats) }
        if priority != disk.priority { line.setPriority(priority) }
        if isDone != disk.isDone { line.setDone(isDone, on: today) }
    }
}

/// "- Groceries" with boxes to tick indented under it.
private struct ListFields: Equatable {
    struct Entry: Equatable {
        var title: String
        var isDone: Bool
        var line: String { "- [\(isDone ? "x" : " ")] \(title)" }
    }

    var marker = "-"
    var name: String
    var folder: String?
    var entries: [Entry]

    init(_ list: TodoList, folder: String?) {
        name = list.name.oneLine
        self.folder = folder
        entries = list.entries.map { Entry(title: $0.title.oneLine, isDone: $0.isDone) }
    }

    /// Nil for an ordinary bullet point.
    init?(_ block: VaultNote.Block, folder: String?) {
        guard let space = block.head.firstIndex(of: " ") else { return nil }
        marker = String(block.head[..<space])
        name = block.head[space...].trimmingCharacters(in: .whitespaces)
        self.folder = folder
        entries = Self.boxes(block.children).map(\.entry)
        if name.isEmpty || name.hasPrefix("[") || (block.id == nil && entries.isEmpty) { return nil }
    }

    static func == (a: ListFields, b: ListFields) -> Bool { a.name == b.name && a.folder == b.folder && a.entries == b.entries }

    private static func boxes(_ children: [String]) -> [(index: Int, entry: Entry)] {
        func indent(_ line: String) -> Int { line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) } }
        let edge = children.filter { !$0.allSatisfy(\.isWhitespace) }.map(indent).min() ?? 0
        return children.enumerated().compactMap { index, line in
            guard indent(line) == edge, let box = TaskLine(line.trimmingCharacters(in: .whitespaces)) else { return nil }
            return (index, Entry(title: box.title, isDone: box.isDone))
        }
    }

    /// Items have no ID: one with another name is another item. The same name twice is counted.
    private static func keys(_ titles: [String]) -> [String] {
        var count: [String: Int] = [:]
        return titles.map { title in
            count[title, default: 0] += 1
            return "\(title)\n\(count[title] ?? 1)"
        }
    }

    static func mergeEntries(children: inout [String], base: [Entry], list: inout TodoList, today: String) {
        let boxes = boxes(children)
        let before = Dictionary(uniqueKeysWithValues: zip(keys(base.map(\.title)), base.map(\.isDone)))
        let diskKeys = keys(boxes.map(\.entry.title)), localKeys = keys(list.entries.map { $0.title.oneLine })
        var entries = list.entries
        var removedLines: [Int] = []
        for (key, box) in zip(diskKeys, boxes) {
            if let i = localKeys.firstIndex(of: key) {
                let done = before[key] == box.entry.isDone ? entries[i].isDone : box.entry.isDone
                entries[i].isDone = done
                if done != box.entry.isDone, let open = children[box.index].firstIndex(of: "[") {
                    let mark = children[box.index].index(after: open)
                    children[box.index].replaceSubrange(mark...mark, with: done ? "x" : " ")
                }
            } else if before[key] != nil {
                removedLines.append(box.index)
            } else {
                entries.append(ListEntry(title: box.entry.title, isDone: box.entry.isDone))
            }
        }
        for index in removedLines.reversed() { children.remove(at: index) }
        let onDisk = Set(diskKeys)
        // New items line up with the ones already there.
        let indent = children.first { !$0.allSatisfy(\.isWhitespace) }?.prefix { $0 == " " || $0 == "\t" } ?? "\t"
        for (key, entry) in zip(localKeys, list.entries) where !onDisk.contains(key) {
            if before[key] != nil {
                entries.removeAll { $0.id == entry.id }
            } else {
                children.append(indent + Entry(title: entry.title.oneLine, isDone: entry.isDone).line)
            }
        }
        if entries != list.entries { list.entries = entries }
    }
}

private struct RoutineFields: Equatable {
    var name: String
    var length: Int
    var kind: TaskKind
    var weekdays: Set<Int>
    /// Nil is the main one.
    var profile: UUID?

    init(_ line: RoutineLine, profile: UUID?) { (name, length, kind, weekdays, self.profile) = (line.name, line.length, line.kind, line.weekdays, profile) }
    init(_ task: RoutineTask) { (name, length, kind, weekdays, profile) = (task.name.oneLine, task.length, task.kind, task.weekdays, task.profileID) }

    func merged(base: RoutineFields, local: RoutineFields) -> RoutineFields {
        var result = self
        if base.name == name { result.name = local.name }
        if base.length == length { result.length = local.length }
        if base.kind == kind { result.kind = local.kind }
        if base.weekdays == weekdays { result.weekdays = local.weekdays }
        if base.profile == profile { result.profile = local.profile }
        return result
    }

    func apply(to task: inout RoutineTask, was local: RoutineFields) {
        if name != local.name { task.name = name }
        (task.length, task.kind, task.weekdays, task.profileID) = (length, kind, weekdays, profile)
    }

    func write(to line: inout RoutineLine) { (line.name, line.length, line.kind, line.weekdays) = (name, length, kind, weekdays) }
}

extension String {
    /// A name as it stands in a note. "%%" would start a comment there and hide every line after it, so its signs are kept apart.
    var oneLine: String { components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces).withoutComments }

    /// A comment that ends inside the text hides nothing else, so it may stay.
    var withoutOpenComment: String { components(separatedBy: "%%").count.isMultiple(of: 2) ? withoutComments : self }

    private var withoutComments: String { replacingOccurrences(of: "%(?=%)", with: #"%\\"#, options: .regularExpression) }
}

private extension BinItem {
    var vaultID: String? {
        switch content {
        case .todo(let item): item.vaultID
        case .list(let list): list.vaultID
        }
    }
}

extension AppData {
    /// When something changed here while the notes were being saved, the merge is done again.
    /// Knowing which line belongs to what keeps that from making copies.
    public mutating func takeVaultLines(from merged: AppData) {
        let lines = Dictionary((merged.todos.map { ($0.id, $0.vaultID) } + merged.lists.map { ($0.id, $0.vaultID) } + merged.tasks.map { ($0.id, $0.vaultID) }), uniquingKeysWith: { first, _ in first })
        for i in todos.indices { todos[i].vaultID = lines[todos[i].id] ?? todos[i].vaultID }
        for i in lists.indices { lists[i].vaultID = lines[lists[i].id] ?? lists[i].vaultID }
        for i in tasks.indices { tasks[i].vaultID = lines[tasks[i].id] ?? tasks[i].vaultID }
    }

    fileprivate func folderName(_ id: UUID?) -> String? { id.flatMap { id in folders.first { $0.id == id }?.name.oneLine } }
}
