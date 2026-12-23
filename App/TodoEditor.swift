import SwiftUI
import DawnlineCore

/// Adds or changes a to-do or a list. New ones can be either.
struct TodoEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private let item: TodoItem?
    private let list: TodoList?
    @State private var isList: Bool
    @State private var name: String
    @State private var symbol: String
    @State private var tint: Tint
    @State private var notes: String
    @State private var hasDate: Bool
    @State private var hasTime: Bool
    @State private var due: Date
    @State private var reminds: Bool
    @State private var repeats: Repeat
    @State private var priority: Priority
    @State private var entries: [ListEntry]
    @State private var confirmsDelete = false
    @FocusState private var focused: UUID?

    init(item: TodoItem?, list: TodoList?) {
        self.item = item
        self.list = list
        _isList = State(initialValue: list != nil)
        _name = State(initialValue: item?.title ?? list?.name ?? "")
        _symbol = State(initialValue: item?.symbol ?? list?.symbol ?? "checkmark.circle.fill")
        _tint = State(initialValue: item?.tint ?? list?.tint ?? .orange)
        _notes = State(initialValue: item?.notes ?? "")
        _hasDate = State(initialValue: item?.due != nil)
        _hasTime = State(initialValue: item?.hasTime ?? false)
        _due = State(initialValue: item?.due ?? Self.nextHour())
        _reminds = State(initialValue: item?.reminds ?? false)
        _repeats = State(initialValue: item?.repeats ?? .never)
        _priority = State(initialValue: item?.priority ?? .none)
        _entries = State(initialValue: list?.entries ?? [])
    }

    private static func nextHour() -> Date {
        let calendar = Calendar.current
        return calendar.nextDate(after: .now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? .now
    }

    private var isNew: Bool { item == nil && list == nil }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    EditorHeader(symbol: symbol, tint: tint, prompt: isList ? "List name" : "What to do", name: $name)
                    if isNew {
                        Picker("Kind", selection: $isList) {
                            Text("To-do").tag(false)
                            Text("List").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.large)
                    }
                    IconPicker(symbol: $symbol)
                    colours
                    if isList { listItems } else { schedule; details }
                    if !isNew { deleteButton }
                }
                .padding(16)
                .animation(.smooth(duration: 0.3), value: hasDate)
                .animation(.smooth(duration: 0.3), value: hasTime)
            }
            .editorPage(title: isNew ? (isList ? "New list" : "New to-do") : (isList ? "Edit list" : "Edit to-do"),
                        top: Palette.skyTop, canSave: !trimmed.isEmpty, save: save)
        }
        .onChange(of: isList) { _, list in
            if list, symbol == "checkmark.circle.fill" { symbol = "checklist" }
            if !list, symbol == "checklist" { symbol = "checkmark.circle.fill" }
        }
    }

    private var colours: some View {
        HStack {
            ForEach(Tint.allCases, id: \.self) { option in
                Button { tint = option } label: {
                    ScallopShape(amount: option == tint ? 1 : 0).fill(option.ink).frame(width: 32, height: 32)
                        .overlay { if option == tint { Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(option.fill) } }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(option == tint ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .tile()
        .animation(.spring(duration: 0.35, bounce: 0.3), value: tint)
        .sensoryFeedback(.selection, trigger: tint)
    }

    private var scheduleCount: Int { hasDate ? (hasTime ? 6 : 5) : 1 }

    private var schedule: some View {
        VStack(spacing: 3) {
            Toggle("Date", isOn: $hasDate).editorRow().tile(0, of: scheduleCount).accessibilityIdentifier("dateToggle")
            if hasDate {
                DatePicker("Day", selection: $due, displayedComponents: .date).editorRow().tile(1, of: scheduleCount)
                Toggle("Time", isOn: $hasTime).editorRow().tile(2, of: scheduleCount)
                if hasTime {
                    DatePicker("At", selection: $due, displayedComponents: .hourAndMinute).editorRow().tile(3, of: scheduleCount)
                }
                Toggle(isOn: $reminds) {
                    Text("Remind me")
                    if !hasTime { Text("At 9:00 that day").font(.subheadline).foregroundStyle(Palette.soft) }
                }
                .editorRow().tile(scheduleCount - 2, of: scheduleCount)
                HStack {
                    Text("Repeat")
                    Spacer()
                    Picker("Repeat", selection: $repeats) {
                        ForEach(Repeat.allCases, id: \.self) { Text($0.label(for: due, calendar: model.calendar)).tag($0) }
                    }
                }
                .editorRow().tile(scheduleCount - 1, of: scheduleCount)
            }
        }
    }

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
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(entry.title)")
                }
                .padding(.leading, 18)
                .padding(.trailing, 6)
                .padding(.vertical, 6)
                .tile(entries.firstIndex(where: { $0.id == entry.id }) ?? 0, of: entries.count + 1)
            }
            Button("Add item", systemImage: "plus", action: addEntry)
                .font(.body.weight(.semibold))
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .tile(entries.count, of: entries.count + 1)
                .accessibilityIdentifier("addItem")
        }
    }

    private var deleteButton: some View {
        Button(isList ? "Delete list" : "Delete to-do", role: .destructive) { confirmsDelete = true }
            .frame(maxWidth: .infinity, minHeight: 54)
            .tint(.red)
            .tile()
            .confirmationDialog(isList ? "Delete this list and its items?" : "Delete this to-do?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let item { model.deleteTodo(item.id) }
                    if let list { model.deleteList(list.id) }
                    dismiss()
                }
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
        if isList {
            let kept = entries.compactMap { entry -> ListEntry? in
                var entry = entry
                entry.title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
                return entry.title.isEmpty ? nil : entry
            }
            model.saveList(TodoList(id: list?.id ?? UUID(), name: trimmed, symbol: symbol, tint: tint, entries: kept))
        } else {
            let date = hasDate ? (hasTime ? due : model.calendar.startOfDay(for: due)) : nil
            var saved = item ?? TodoItem(title: trimmed)
            saved.title = trimmed
            saved.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            saved.symbol = symbol
            saved.tint = tint
            saved.priority = priority
            saved.reminds = hasDate && reminds
            saved.schedule(due: date, hasTime: hasTime, repeats: repeats)
            model.saveTodo(saved)
        }
        dismiss()
    }
}

private extension View {
    func editorRow() -> some View {
        foregroundStyle(Palette.ink).padding(.horizontal, 18).padding(.vertical, 9).frame(minHeight: 56)
    }
}
