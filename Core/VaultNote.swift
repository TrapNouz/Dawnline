import Foundation

/// A Markdown note as lines Dawnline understands and lines it only passes through.
/// `text` gives back exactly what was read until something is changed.
struct VaultNote {
    /// A list item at the left edge, with everything indented under it.
    struct Block {
        /// The first line without its block ID.
        var head: String
        var children: [String]
        /// Obsidian's own way to name a line: `^abc123` at its end.
        var id: String?
        private var original: String?

        init(head: String, children: [String] = [], id: String?) {
            self.head = head
            self.children = children
            self.id = id
        }

        fileprivate init(line: String, children: [String]) {
            self.children = children
            var words = line.trimmingTrailingSpace().components(separatedBy: " ")
            if words.count > 2, let last = words.last, last.count > 1, last.hasPrefix("^"),
               last.dropFirst().allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) {
                id = String(last.dropFirst())
                words.removeLast()
            }
            head = words.joined(separator: " ").trimmingTrailingSpace()
            original = line
        }

        fileprivate var firstLine: String {
            let line = id.map { "\(head) ^\($0)" } ?? head
            // Spaces at the end of an untouched line are not ours to remove.
            if let original, original.trimmingTrailingSpace() == line { return original }
            return line
        }
    }

    enum Element {
        case text(String)
        /// Inside a code block, a comment or the properties at the top: never read, never changed.
        case fixed(String)
        case block(Block)

        var isBlank: Bool { if case .text(let line) = self { line.allSatisfy(\.isWhitespace) } else { false } }
        /// The name in "## Name".
        var folderHeading: String? {
            guard case .text(let line) = self, line.hasPrefix("## ") else { return nil }
            let name = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : name
        }
        var isMainHeading: Bool { if case .text(let line) = self { line.hasPrefix("# ") } else { false } }
    }

    var elements: [Element] = []
    private let newline: String

    init(_ text: String) {
        newline = text.contains("\r\n") ? "\r\n" : "\n"
        let lines = text.components(separatedBy: newline)
        var seen = Set<String>()
        var fence: String?
        var isComment = false, isProperties = lines.first == "---"
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            if isProperties {
                elements.append(.fixed(line))
                if index > 1, line == "---" { isProperties = false }
                continue
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let open = fence {
                elements.append(.fixed(line))
                if trimmed.hasPrefix(open) { fence = nil }
                continue
            }
            if !isComment, let mark = ["```", "~~~"].first(where: trimmed.hasPrefix) {
                fence = mark
                elements.append(.fixed(line))
                continue
            }
            let marks = line.components(separatedBy: "%%").count - 1
            if isComment || !marks.isMultiple(of: 2) {
                if !marks.isMultiple(of: 2) { isComment.toggle() }
                elements.append(.fixed(line))
                continue
            }
            guard Self.isListItem(line) else {
                elements.append(.text(line))
                continue
            }
            var children: [String] = []
            while index < lines.count {
                // Blank lines belong to the item only when more of it follows.
                guard let next = lines[index...].firstIndex(where: { !$0.allSatisfy(\.isWhitespace) }), lines[next].first == " " || lines[next].first == "\t" else { break }
                children += lines[index...next]
                index = next + 1
            }
            var block = Block(line: line, children: children)
            // A copied line has a copied ID. Only the first keeps it.
            if let id = block.id, !seen.insert(id).inserted { block.id = nil }
            elements.append(.block(block))
        }
    }

    var text: String {
        elements.flatMap { element -> [String] in
            switch element {
            case .text(let line), .fixed(let line): [line]
            case .block(let block): [block.firstLine] + block.children
            }
        }.joined(separator: newline)
    }

    var ids: Set<String> { Set(elements.compactMap { if case .block(let block) = $0 { block.id } else { nil } }) }

    private static func isListItem(_ line: String) -> Bool {
        guard let space = line.firstIndex(of: " "), space != line.startIndex else { return false }
        let marker = line[..<space]
        let numbered = marker.count > 1 && (marker.last == "." || marker.last == ")") && marker.dropLast().allSatisfy { $0.isASCII && $0.isNumber }
        guard ["-", "*", "+"].contains(marker) || numbered else { return false }
        // "* * *" is a line across the page.
        return !line.allSatisfy { "*-_ ".contains($0) }
    }

    // MARK: Folders

    /// The folder heading each element is under.
    var sections: [String?] {
        var current: String?
        return elements.map { element in
            if let name = element.folderHeading { current = name } else if element.isMainHeading { current = nil }
            return current
        }
    }

    func headingIndex(_ name: String) -> Int? { elements.firstIndex { $0.folderHeading.map { $0.isSameName(as: name) } ?? false } }

    /// Adds a block at the end of its folder, making the heading when there is none.
    mutating func insert(_ block: Block, inFolder folder: String?) {
        var start = 0
        if let folder {
            guard let heading = headingIndex(folder) else {
                while elements.last?.isBlank == true { elements.removeLast() }
                if !elements.isEmpty { elements.append(.text("")) }
                elements += [.text("## \(folder)"), .text(""), .block(block), .text("")]
                return
            }
            start = heading + 1
        }
        let end = elements[start...].firstIndex { $0.folderHeading != nil || (folder != nil && $0.isMainHeading) } ?? elements.count
        if var place = elements[start..<end].lastIndex(where: { if case .block = $0 { true } else { false } }) {
            place += 1
            // Text right below an item is part of it.
            while place < end, !elements[place].isBlank { place += 1 }
            elements.insert(.block(block), at: place)
            return
        }
        var place = end
        while place > start, elements[place - 1].isBlank { place -= 1 }
        var added: [Element] = [.block(block)]
        if place > 0 { added.insert(.text(""), at: 0) }
        if place == elements.count || !elements[place].isBlank { added.append(.text("")) }
        elements.insert(contentsOf: added, at: place)
    }

    /// Removes a heading that has nothing under it any more.
    mutating func removeHeadingIfEmpty(_ name: String) {
        guard let heading = headingIndex(name) else { return }
        let end = elements[(heading + 1)...].firstIndex { $0.folderHeading != nil || $0.isMainHeading } ?? elements.count
        guard elements[(heading + 1)..<end].allSatisfy(\.isBlank) else { return }
        elements.removeSubrange(heading..<end)
        if elements.last?.isBlank == false { elements.append(.text("")) }
        while elements.count > 1, elements[elements.count - 1].isBlank, elements[elements.count - 2].isBlank { elements.removeLast() }
    }
}

extension String {
    func trimmingTrailingSpace() -> String {
        var text = Substring(self)
        while let last = text.last, last.isWhitespace { text.removeLast() }
        return String(text)
    }

    func isSameName(as other: String) -> Bool { caseInsensitiveCompare(other) == .orderedSame }
}

// MARK: Task lines

/// "- [ ] Call the dentist ⏰ 14:30 🔼 🔁 every week 📅 2026-12-23", as Obsidian's Tasks plugin writes it.
/// Like that plugin, details are read from the end of the line.
struct TaskLine {
    private(set) var marker: String
    private(set) var state: Character
    var title: String
    private(set) var date: String?
    private(set) var time: String?
    private(set) var priority: Priority = .none
    private(set) var repeats: Repeat = .never
    private(set) var doneDate: String?
    /// How the last two were written. A repeat Dawnline has no name for is kept word for word.
    private var priorityText: String?
    private(set) var repeatText: String?
    /// Details Dawnline does not use, such as a start date.
    private var others: [String] = []

    var isDone: Bool { "xX-".contains(state) }

    init(title: String) {
        marker = "-"
        state = " "
        self.title = title
    }

    init?(_ head: String) {
        guard let space = head.firstIndex(of: " ") else { return nil }
        let rest = Array(head[head.index(after: space)...])
        guard rest.count > 4, rest[0] == "[", rest[2] == "]", rest[3] == " " else { return nil }
        marker = String(head[..<space])
        state = rest[1]
        title = ""
        var words = String(rest[4...]).components(separatedBy: " ").flatMap(Self.split)
        var tags: [String] = []
        while let last = words.last {
            let before = words.count > 1 ? words[words.count - 2].plain : ""
            if last.isEmpty {
                words.removeLast()
            } else if last.hasPrefix("#"), last.count > 1 {
                tags.insert(words.removeLast(), at: 0)
            } else if let known = Self.priorities[last.plain], priorityText == nil {
                priority = known
                priorityText = words.removeLast()
            } else if before == "📅", date == nil, last.isDay {
                date = last
                words.removeLast(2)
            } else if before == "✅", doneDate == nil, last.isDay {
                doneDate = last
                words.removeLast(2)
            } else if before == "⏰", time == nil, let clock = last.clock {
                time = clock
                words.removeLast(2)
            } else if words.count > 2, words[words.count - 3].plain == "⏰", time == nil, before.isDay, let clock = last.clock {
                time = clock
                words.removeLast(3)
            } else if ["⏳", "🛫", "➕", "❌"].contains(before) && last.isDay || ["🆔", "⛔", "🏁"].contains(before) {
                others.insert(words.suffix(2).joined(separator: " "), at: 0)
                words.removeLast(2)
            } else if repeatText == nil, let start = words.lastIndex(where: { $0.plain == "🔁" }), start + 1 < words.count, words[start + 1].lowercased() == "every",
                      !words[(start + 1)...].contains(where: { $0.first.map { Self.marks.contains(String($0).plain) } ?? false }) {
                let rule = words[(start + 1)...].joined(separator: " ").trimmingTrailingSpace()
                repeatText = rule
                repeats = Self.rules.first { $0.text == rule.lowercased() }?.repeats ?? .never
                words.removeSubrange(start...)
            } else {
                break
            }
        }
        title = (words + tags).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        if date == nil {
            // A time or a repeat means nothing to Dawnline without a day.
            if let time { title += " ⏰ \(time)" }
            time = nil
            repeats = .never
        }
        if title.isEmpty { return nil }
    }

    var head: String {
        var parts = ["\(marker) [\(state)] \(title)"]
        if let time { parts.append("⏰ \(time)") }
        parts += others
        if let priorityText { parts.append(priorityText) }
        if let repeatText { parts.append("🔁 \(repeatText)") }
        if let date { parts.append("📅 \(date)") }
        if let doneDate { parts.append("✅ \(doneDate)") }
        return parts.joined(separator: " ")
    }

    mutating func setDone(_ done: Bool, on day: String) {
        state = done ? "x" : " "
        doneDate = done ? day : nil
    }

    mutating func setDue(date: String?, time: String?) {
        self.date = date
        self.time = date == nil ? nil : time
    }

    mutating func setRepeats(_ new: Repeat) {
        repeats = new
        repeatText = Self.rules.first { $0.repeats == new }?.text
    }

    mutating func setPriority(_ new: Priority) {
        priority = new
        priorityText = [.high: "⏫", .medium: "🔼", .low: "🔽"][new]
    }

    /// The plugin leaves a ticked copy behind when it makes the next one. That copy no longer repeats.
    mutating func stopRepeating() { repeats = .never }

    private static let priorities: [String: Priority] = ["🔺": .high, "⏫": .high, "🔼": .medium, "🔽": .low, "⏬": .low]
    private static let rules: [(text: String, repeats: Repeat)] = [("every day", .daily), ("every weekday", .weekdays), ("every week", .weekly), ("every month", .monthly)]
    private static let marks = Set(["📅", "✅", "⏰", "⏳", "🛫", "➕", "❌", "🆔", "⛔", "🏁", "🔁"]).union(priorities.keys)

    /// "📅2026-12-23" is as good as "📅 2026-12-23".
    private static func split(_ word: String) -> [String] {
        guard let first = word.first, word.count > 1, marks.contains(String(first).plain) else { return [word] }
        return [String(first), String(word.dropFirst())]
    }
}

private extension String {
    /// Without the invisible mark some keyboards add to an emoji.
    var plain: String { replacingOccurrences(of: "\u{FE0F}", with: "") }

    var isDay: Bool {
        let parts = components(separatedBy: "-")
        guard parts.map(\.count) == [4, 2, 2], let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return false }
        return DateComponents(calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day).isValidDate
    }

    var clock: String? {
        let parts = components(separatedBy: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]), parts[1].count == 2, (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return String(format: "%02d:%02d", hour, minute)
    }
}

// MARK: Routine lines

/// "- Drink water (2 min, 500 ml, 4 bottles)", "- Get dressed (5 min, weekdays)" or "- Skincare (7 min 32 sec)".
struct RoutineLine {
    private(set) var start: String
    var name: String
    /// In seconds.
    var length = 300
    var kind = TaskKind.timed
    var weekdays = RoutineTask.everyDay

    init(name: String) {
        start = "-"
        self.name = name
    }

    init?(_ head: String) {
        guard let space = head.firstIndex(of: " ") else { return nil }
        start = String(head[..<space])
        name = head[space...].trimmingCharacters(in: .whitespaces)
        // Someone may like boxes to tick. They stay, and mean nothing here.
        if name.count > 4, name.hasPrefix("["), Array(name)[2] == "]" {
            start += " " + name.prefix(3)
            name = name.dropFirst(3).trimmingCharacters(in: .whitespaces)
        }
        if name.hasSuffix(")"), let open = name.lastIndex(of: "("), read(String(name[name.index(after: open)...].dropLast())) {
            name = name[..<open].trimmingCharacters(in: .whitespaces)
        }
        if name.isEmpty { return nil }
    }

    var head: String {
        var parts = [RunSettings.text(length)]
        if case .water(let bottleML, let goal) = kind { parts += ["\(bottleML) ml", goal == 1 ? "1 bottle" : "\(goal) bottles"] }
        switch weekdays {
        case RoutineTask.everyDay: break
        case Self.workdays: parts.append("weekdays")
        case Self.weekend: parts.append("weekends")
        default: parts.append([2, 3, 4, 5, 6, 7, 1].filter(weekdays.contains).map { Self.dayNames[$0 - 1].capitalized }.joined(separator: " "))
        }
        return "\(start) \(name) (\(parts.joined(separator: ", ")))"
    }

    private static let dayNames = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
    private static let workdays = Set(2...6)
    private static let weekend: Set<Int> = [1, 7]

    /// False when the brackets hold anything else, so "Call (mom)" keeps its name.
    private mutating func read(_ details: String) -> Bool {
        var length: Int?, bottleML: Int?, goal: Int?, days: Set<Int>?
        for part in details.lowercased().components(separatedBy: ",") {
            let words = part.split(separator: " ").map(String.init)
            if let seconds = Self.seconds(words) {
                length = seconds == 0 ? 60 : min(RoutineTask.longest, max(RoutineTask.shortest, seconds))
            } else if words.count == 2, let number = Int(words[0]) {
                switch words[1] {
                case "ml": bottleML = min(1500, max(100, number))
                case "bottle", "bottles": goal = min(12, max(1, number))
                default: return false
                }
            } else if words == ["weekdays"] {
                days = Self.workdays
            } else if words == ["weekends"] {
                days = Self.weekend
            } else {
                let found = words.compactMap { word in word.count >= 3 ? Self.dayNames.firstIndex(of: String(word.prefix(3))) : nil }
                guard !words.isEmpty, found.count == words.count else { return false }
                days = Set(found.map { $0 + 1 })
            }
        }
        guard let length else { return false }
        self.length = length
        if bottleML != nil || goal != nil { kind = .water(bottleML: bottleML ?? 500, goal: goal ?? 4) }
        weekdays = days ?? RoutineTask.everyDay
        return true
    }

    /// Of "5 min", "7 min 32 sec" or "40 sec". Nil for anything else.
    private static func seconds(_ words: [String]) -> Int? {
        let numbers = stride(from: 0, to: words.count, by: 2).compactMap { Int(words[$0]) }, units = stride(from: 1, to: words.count, by: 2).map { words[$0] }
        func isMinutes(_ unit: String) -> Bool { ["min", "mins", "minute", "minutes"].contains(unit) }
        func isSeconds(_ unit: String) -> Bool { ["sec", "secs", "second", "seconds"].contains(unit) }
        guard numbers.count == units.count, numbers.allSatisfy({ (0...100_000).contains($0) }) else { return nil }
        switch units.count {
        case 1 where isMinutes(units[0]): return numbers[0] * 60
        case 1 where isSeconds(units[0]): return numbers[0]
        case 2 where isMinutes(units[0]) && isSeconds(units[1]): return numbers[0] * 60 + numbers[1]
        default: return nil
        }
    }
}
