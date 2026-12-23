import SwiftUI
import DawnlineCore

struct TodoScreen: View {
    @Environment(AppModel.self) private var model
    @State private var showsDone = false

    var body: some View {
        let sections = TodoSections(model.data, now: .now, calendar: model.calendar)
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today").font(.largeTitle.weight(.bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                    Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.body).foregroundStyle(Palette.soft)
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)

                if model.data.todos.isEmpty && model.data.lists.isEmpty && model.data.folders.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing to do yet", systemImage: "checklist")
                    } description: {
                        Text("Add a reminder, a to-do, a list or a folder.")
                    } actions: {
                        Button("Add a to-do") { model.sheet = .newTodo(folder: nil) }.buttonStyle(MorphButtonStyle(kind: .tonal, height: 52)).frame(width: 200)
                    }
                    .padding(.top, 60)
                } else {
                    group("Reminders", sections.today)
                    if !sections.folders.isEmpty {
                        VStack(spacing: 10) { ForEach(sections.folders) { FolderGroup(section: $0) } }
                    }
                    ForEach(sections.lists) { list in ListGroup(list: list) }
                    group("Upcoming", sections.upcoming)
                    if !sections.done.isEmpty { doneGroup(sections.done) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .coversStatusBar()
        .background {
            Palette.page
                .overlay(alignment: .top) { LinearGradient(colors: [Palette.skyTop, Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 320) }
                .ignoresSafeArea()
        }
    }

    @ViewBuilder private func group(_ title: LocalizedStringKey, _ items: [TodoItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).sectionTitle().padding(.horizontal, 16)
                rows(items)
            }
        }
    }

    private func rows(_ items: [TodoItem]) -> some View {
        VStack(spacing: 3) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in TodoRow(item: item, index: index, count: items.count) }
        }
    }

    private func doneGroup(_ items: [TodoItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.smooth) { showsDone.toggle() } } label: {
                HStack {
                    Text("Done").sectionTitle()
                    Text("\(items.count)").foregroundStyle(Palette.soft)
                    Spacer()
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).rotationEffect(.degrees(showsDone ? 180 : 0))
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsDone ? "Shown" : "Hidden")
            if showsDone { rows(items) }
        }
    }
}

struct TodoRow: View {
    @Environment(AppModel.self) private var model
    let item: TodoItem
    let index: Int
    let count: Int

    var body: some View {
        HStack(spacing: 14) {
            Button { model.sheet = .editTodo(item) } label: {
                HStack(spacing: 14) {
                    Badge(symbol: item.symbol, scalloped: item.isDone, fill: item.tint.fill, ink: item.tint.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if item.priority != .none {
                                Text(String(repeating: "!", count: item.priority.rawValue)).foregroundStyle(Tint.orange.ink).fontWeight(.bold)
                                    .accessibilityLabel(item.priority.label)
                            }
                            Text(item.title).foregroundStyle(Palette.ink)
                        }
                        .font(.body.weight(.medium))
                        if let detail { Text(detail).font(.subheadline).foregroundStyle(isLate ? Tint.pink.ink : Palette.soft) }
                    }
                    .opacity(item.isDone ? 0.65 : 1)
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens it to make changes")
            Button { withAnimation(.smooth(duration: 0.3)) { model.toggle(item) } } label: {
                TickMark(on: item.isDone).frame(width: 52, height: 52).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isDone ? "Mark \(item.title) not done" : "Mark \(item.title) done")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 9)
        .tile(index, of: count, single: item.isDone)
        .tracksPlace(of: item.id, in: model.trash)
        .sensoryFeedback(.success, trigger: item.isDone) { _, done in done }
        .contextMenu {
            Button("Edit", systemImage: "pencil") { model.sheet = .editTodo(item) }
            Button("Delete", systemImage: "trash", role: .destructive) { model.throwAway(item.id) }
        }
    }

    private var isLate: Bool {
        guard !item.isDone, let due = item.due else { return false }
        return item.hasTime ? due < .now : due < model.calendar.startOfDay(for: .now)
    }

    private var detail: String? {
        guard let due = item.due else { return item.notes.isEmpty ? nil : item.notes }
        var parts: [String] = []
        if !model.calendar.isDateInToday(due) {
            parts.append(model.calendar.isDateInTomorrow(due) ? "Tomorrow" : model.calendar.isDateInYesterday(due) ? "Yesterday"
                         : due.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
        }
        if item.hasTime { parts.append(due.formatted(date: .omitted, time: .shortened)) }
        if item.repeats != .never { parts.append(item.repeats.label(for: due, calendar: model.calendar)) }
        if parts.isEmpty { parts.append("Today") }
        return parts.joined(separator: ", ")
    }
}

extension Priority {
    var label: LocalizedStringKey {
        switch self {
        case .none: "None"
        case .low: "Low priority"
        case .medium: "Medium priority"
        case .high: "High priority"
        }
    }
}

extension Repeat {
    func label(for date: Date, calendar: Calendar) -> String {
        switch self {
        case .never: "Never"
        case .daily: "Every day"
        case .weekdays: "Monday to Friday"
        case .weekly: "Every \(calendar.weekdaySymbols[calendar.component(.weekday, from: date) - 1])"
        case .monthly: "Every month"
        }
    }
}

struct ListGroup: View {
    @Environment(AppModel.self) private var model
    let list: TodoList

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { model.sheet = .editList(list) } label: {
                HStack(spacing: 10) {
                    Image(systemName: list.symbol).font(.body.weight(.semibold)).foregroundStyle(list.tint.ink).accessibilityHidden(true)
                    Text(list.name).sectionTitle().multilineTextAlignment(.leading)
                    Spacer()
                    Text("\(list.doneCount) of \(list.entries.count)").font(.subheadline).foregroundStyle(Palette.soft).contentTransition(.numericText())
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 32)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the list to make changes")
            .contextMenu {
                Button("Edit", systemImage: "pencil") { model.sheet = .editList(list) }
                Button("Delete list", systemImage: "trash", role: .destructive) { model.throwAway(list.id) }
            }
            .tracksPlace(of: list.id, in: model.trash)
            VStack(spacing: 3) {
                ForEach(Array(list.entries.enumerated()), id: \.element.id) { index, entry in
                    Button { withAnimation(.smooth(duration: 0.3)) { model.toggle(entry, in: list) } } label: {
                        HStack {
                            Text(entry.title).foregroundStyle(Palette.ink).opacity(entry.isDone ? 0.65 : 1).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            TickMark(on: entry.isDone)
                        }
                        .padding(.leading, 20)
                        .padding(.trailing, 16)
                        .padding(.vertical, 13)
                        .tile(index, of: list.entries.count, single: entry.isDone)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(entry.isDone ? .isSelected : [])
                }
                if list.entries.isEmpty {
                    Button("Add the first item", systemImage: "plus") { model.sheet = .editList(list) }
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                        .tile()
                }
            }
        }
    }
}
