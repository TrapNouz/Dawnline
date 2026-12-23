import SwiftUI
import DawnlineCore

/// Adds or changes a to-do, a list or a folder. New ones can be any of them.
struct TodoEditor: View {
    private enum Kind: CaseIterable {
        case todo, list, folder

        var fallback: String {
            switch self {
            case .todo: "checkmark.circle.fill"
            case .list: "checklist"
            case .folder: "folder.fill"
            }
        }
        var label: LocalizedStringKey {
            switch self {
            case .todo: "To-do"
            case .list: "List"
            case .folder: "Folder"
            }
        }
        var prompt: LocalizedStringKey {
            switch self {
            case .todo: "What to do"
            case .list: "List name"
            case .folder: "Folder name"
            }
        }
        var newTitle: LocalizedStringKey {
            switch self {
            case .todo: "New to-do"
            case .list: "New list"
            case .folder: "New folder"
            }
        }
        var editTitle: LocalizedStringKey {
            switch self {
            case .todo: "Edit to-do"
            case .list: "Edit list"
            case .folder: "Edit folder"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let item: TodoItem?
    private let list: TodoList?
    private let folder: TodoFolder?
    @State private var kind: Kind
    @State private var name: String
    @State private var icon: AutoIcon
    @State private var tint: Tint
    @State private var folderID: UUID?
    @State private var keepsUpcoming: Bool
    @State private var removesDone: Bool
    @State private var notes: String
    @State private var hasDate: Bool
    @State private var hasTime: Bool
    @State private var due: Date
    @State private var reminds: Bool
    @State private var repeats: Repeat
    @State private var priority: Priority
    @State private var entries: [ListEntry]
    @FocusState private var focused: UUID?

    init(item: TodoItem? = nil, list: TodoList? = nil, folder: TodoFolder? = nil, folderID: UUID? = nil) {
        self.item = item
        self.list = list
        self.folder = folder
        let kind: Kind = list != nil ? .list : folder != nil ? .folder : .todo
        let name = item?.title ?? list?.name ?? folder?.name ?? ""
        _kind = State(initialValue: kind)
        _name = State(initialValue: name)
        _icon = State(initialValue: AutoIcon(symbol: item?.symbol ?? list?.symbol ?? folder?.symbol, name: name, fallback: kind.fallback))
        _tint = State(initialValue: item?.tint ?? list?.tint ?? folder?.tint ?? .orange)
        _removesDone = State(initialValue: list?.removesDone ?? false)
        _keepsUpcoming = State(initialValue: folder?.keepsUpcoming ?? false)
        _folderID = State(initialValue: item?.folderID ?? list?.folderID ?? folderID)
        _notes = State(initialValue: item?.notes ?? "")
        _hasDate = State(initialValue: item?.due != nil)
        _hasTime = State(initialValue: item?.hasTime ?? false)
        _due = State(initialValue: Self.date(for: item))
        _reminds = State(initialValue: item?.reminds ?? false)
        _repeats = State(initialValue: item?.repeats ?? .never)
        _priority = State(initialValue: item?.priority ?? .none)
        _entries = State(initialValue: list?.entries ?? [])
    }

    /// What the pickers start with: the next full hour today, or 9:00 on a day that has no time yet.
    private static func date(for item: TodoItem?) -> Date {
        let calendar = Calendar.current
        if let item, let due = item.due { return item.hasTime ? due : calendar.date(bySettingHour: 9, minute: 0, second: 0, of: due) ?? due }
        let next = calendar.nextDate(after: .now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? .now
        // Late in the evening that would be tomorrow.
        return calendar.isDateInToday(next) ? next : calendar.date(bySettingHour: 23, minute: 59, second: 0, of: .now) ?? next
    }

    private var isNew: Bool { item == nil && list == nil && folder == nil }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    EditorHeader(symbol: icon.symbol, tint: tint, prompt: kind.prompt, name: $name)
                    if isNew {
                        Picker("Kind", selection: $kind) { ForEach(Kind.allCases, id: \.self) { Text($0.label).tag($0) } }
                        .pickerStyle(.segmented)
                        .controlSize(.large)
                    }
                    IconPicker(name: name, icon: $icon)
                    TintPicker(tint: $tint)
                    switch kind {
                    case .todo:
                        Group {
                            schedule
                            details
                        }
                        .transition(.swap(reduceMotion))
                    case .list:
                        Group {
                            listItems
                            doneChoice
                        }
                        .transition(.swap(reduceMotion))
                    case .folder: upcomingChoice.transition(.swap(reduceMotion))
                    }
                    if kind != .folder, !model.data.folders.isEmpty { folderRow.transition(.settle(reduceMotion)) }
                    if item != nil || list != nil { deleteButton }
                }
                .padding(16)
                .animation(.smooth(duration: 0.3), value: hasDate)
                .animation(.smooth(duration: 0.3), value: hasTime)
                .animation(.smooth(duration: 0.35), value: kind)
                .animation(.smooth(duration: 0.3), value: removesDone)
                .animation(.smooth(duration: 0.3), value: keepsUpcoming)
            }
            .editorPage(title: isNew ? kind.newTitle : kind.editTitle,
                        top: Palette.skyTop, canSave: !trimmed.isEmpty, save: save)
        }
        .onChange(of: kind) { icon.update(name: name, fallback: kind.fallback) }
        .onChange(of: name) { icon.update(name: name, fallback: kind.fallback) }
    }

    private var scheduleCount: Int { hasDate ? (hasTime ? 6 : 5) : 1 }

    private var schedule: some View {
        VStack(spacing: 3) {
            Toggle("Date", isOn: $hasDate).editorRow().tile(0, of: scheduleCount).accessibilityIdentifier("dateToggle").zIndex(2)
            if hasDate {
                DatePicker("Day", selection: $due, displayedComponents: .date).editorRow().tile(1, of: scheduleCount).transition(unfold(0))
                Toggle("Time", isOn: $hasTime).editorRow().tile(2, of: scheduleCount).zIndex(1).transition(unfold(1))
                if hasTime {
                    DatePicker("At", selection: $due, displayedComponents: .hourAndMinute).editorRow().tile(3, of: scheduleCount).transition(unfold(0))
                }
                Toggle(isOn: $reminds) {
                    Text("Remind me")
                    if !hasTime { Text("At 9:00 that day").font(.subheadline).foregroundStyle(Palette.soft) }
                }
                .editorRow().tile(scheduleCount - 2, of: scheduleCount).transition(unfold(2))
                HStack {
                    Text("Repeat")
                    Spacer()
                    Picker("Repeat", selection: $repeats) {
                        ForEach(Repeat.allCases, id: \.self) { Text($0.label(for: due, calendar: model.calendar)).tag($0) }
                    }
                }
                .editorRow().tile(scheduleCount - 1, of: scheduleCount).transition(unfold(3))
            }
        }
    }

    /// Out from behind the switch that turned it on.
    private func unfold(_ index: Int) -> AnyTransition { .unfold(index, reduceMotion: reduceMotion) }

    private var details: some View {
        VStack(spacing: 3) {
            HStack {
                Text("Priority")
                Spacer()
                Picker("Priority", selection: $priority) {
                    Text("None").tag(Priority.none)
                    Text("Low").tag(Priority.low)
                    Text("Medium").tag(Priority.medium)
                    Text("High").tag(Priority.high)
                }
            }
            .editorRow().tile(0, of: 2)
            TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...8).editorRow().tile(1, of: 2)
        }
    }

    private var listItems: some View {
        VStack(spacing: 3) {
            ForEach($entries) { $entry in
                HStack {
                    TextField("Item", text: $entry.title)
                        .focused($focused, equals: entry.id)
                        .submitLabel(.next)
                        .onSubmit(addEntry)
                    Button { withAnimation(.smooth) { entries.removeAll { $0.id == entry.id } } } label: {
                        Image(systemName: "minus.circle.fill").font(.title3).foregroundStyle(Palette.quietInk).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.press(0.85))
                    .accessibilityLabel("Remove \(entry.title)")
                }
                .padding(.leading, 18)
                .padding(.trailing, 6)
                .padding(.vertical, 6)
                .tile(entries.firstIndex(where: { $0.id == entry.id }) ?? 0, of: entries.count + 1)
                .transition(.settle(reduceMotion))
            }
            Button("Add item", systemImage: "plus", action: addEntry)
                .font(.body.weight(.semibold))
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .tile(entries.count, of: entries.count + 1)
                .accessibilityIdentifier("addItem")
        }
    }

    private var doneChoice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Remove items when done", isOn: $removesDone).editorRow().tile().accessibilityIdentifier("removesDone")
            Text(removesDone ? "A ticked item leaves the list after 2 seconds. Tap it again before that to keep it." : "Ticked items stay on the list.")
                .font(.footnote)
                .foregroundStyle(Palette.soft)
                .contentTransition(.opacity)
                .padding(.horizontal, 18)
        }
    }

    private var upcomingChoice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Show upcoming tasks in this folder", isOn: $keepsUpcoming).editorRow().tile().accessibilityIdentifier("keepsUpcoming")
            Text(keepsUpcoming ? "Later tasks are at the bottom of this folder." : "Later tasks wait in Upcoming and show here on their day.")
                .font(.footnote)
                .foregroundStyle(Palette.soft)
                .contentTransition(.opacity)
                .padding(.horizontal, 18)
        }
    }

    private var folderRow: some View {
        HStack {
            Text("Folder")
            Spacer()
            Picker("Folder", selection: $folderID) {
                Text("None").tag(UUID?.none)
                ForEach(model.data.folders) { Label($0.name, systemImage: $0.symbol).tag(UUID?.some($0.id)) }
            }
            .accessibilityIdentifier("folderPicker")
        }
        .editorRow()
        .tile()
    }

    /// No question first: it can be taken back out of the bin.
    private var deleteButton: some View {
        VStack(spacing: 10) {
            Button(kind == .list ? "Delete list" : "Delete to-do", role: .destructive) {
                if let id = item?.id ?? list?.id { model.throwAwayAfterClosing(id) }
                dismiss()
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .tint(.red)
            .tile()
            Text(item?.reminderID == nil ? "It goes to the bin." : "It goes to the bin, and is deleted from Apple's Reminders app.")
                .font(.subheadline)
                .foregroundStyle(Palette.soft)
        }
    }

    private func addEntry() {
        if let last = entries.last, last.title.trimmingCharacters(in: .whitespaces).isEmpty {
            focused = last.id
            return
        }
        let entry = ListEntry(title: "")
        withAnimation(.smooth) { entries.append(entry) }
        focused = entry.id
    }

    private func save() {
        switch kind {
        case .todo:
            let date = hasDate ? (hasTime ? due : model.calendar.startOfDay(for: due)) : nil
            var saved = item ?? TodoItem(title: trimmed)
            saved.title = trimmed
            saved.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            saved.symbol = icon.symbol
            saved.tint = tint
            saved.folderID = folderID
            saved.priority = priority
            saved.reminds = hasDate && reminds
            saved.reschedule(due: date, hasTime: hasTime, repeats: repeats, now: .now, calendar: model.calendar)
            withAnimation(Motion.behindSheet) { model.saveTodo(saved) }
        case .list:
            let kept = entries.compactMap { entry -> ListEntry? in
                var entry = entry
                entry.title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
                return entry.title.isEmpty ? nil : entry
            }
            var saved = TodoList(id: list?.id ?? UUID(), name: trimmed, symbol: icon.symbol, tint: tint, entries: kept)
            saved.folderID = folderID
            saved.removesDone = removesDone
            withAnimation(Motion.behindSheet) { model.saveList(saved) }
        case .folder:
            var saved = folder ?? TodoFolder(name: trimmed)
            saved.name = trimmed
            saved.symbol = icon.symbol
            saved.tint = tint
            saved.keepsUpcoming = keepsUpcoming
            withAnimation(Motion.behindSheet) { model.saveFolder(saved) }
        }
        dismiss()
    }
}

private extension View {
    func editorRow() -> some View {
        foregroundStyle(Palette.ink).padding(.horizontal, 18).padding(.vertical, 9).frame(minHeight: 56)
    }
}
