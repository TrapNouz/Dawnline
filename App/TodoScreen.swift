import SwiftUI
import DawnlineCore

struct TodoScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: ScrollPosition
    @State private var showsAllDone = false

    /// `start` is how far down the page was when it was last left.
    init(start: Double) { _position = State(initialValue: start > 1 ? ScrollPosition(y: start) : ScrollPosition(edge: .top)) }

    var body: some View {
        // Reading the day makes the page sort itself again at midnight.
        let today = model.today
        let sections = TodoSections(model.data, now: .now, calendar: model.calendar)
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Today").font(.largeTitle.weight(.bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                            Text(today.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.body).foregroundStyle(Palette.soft)
                        }
                        .padding(.leading, 16)
                        .padding(.top, 12)
                        Spacer(minLength: 8)
                        if !isEmpty { SectionMenu().transition(.pop(reduceMotion)) }
                    }
                    .padding(.trailing, 4)
                    .padding(.top, 8)

                    if isEmpty {
                        ContentUnavailableView {
                            Label("Nothing to do yet", systemImage: "checklist")
                        } description: {
                            Text("Add a reminder, a to-do, a list or a folder.")
                        } actions: {
                            Button("Add a to-do") { model.sheet = .newTodo(folder: nil) }.buttonStyle(MorphButtonStyle(kind: .tonal, height: 52)).frame(width: 200)
                        }
                        .padding(.top, 60)
                        .transition(.settle(reduceMotion))
                    } else {
                        content(sections) {
                            withAnimation(.smooth) {
                                model.change {
                                    $0.todoView.show(.upcoming, true)
                                    $0.todoView.opensUpcoming = true
                                }
                            }
                            Task {
                                try? await Task.sleep(for: .milliseconds(80))
                                withAnimation(.smooth(duration: 0.5)) { scroller.scrollTo(TodoPart.upcoming, anchor: .top) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in model.todoScroll = y }
        .scrollIndicators(.hidden)
        .coversStatusBar()
        .background {
            Palette.page
                .overlay(alignment: .top) { LinearGradient(colors: [Palette.skyTop, Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 320) }
                .ignoresSafeArea()
        }
    }

    private var isEmpty: Bool { model.data.todos.isEmpty && model.data.lists.isEmpty && model.data.folders.isEmpty }

    @ViewBuilder private func content(_ sections: TodoSections, openUpcoming: @escaping () -> Void) -> some View {
        let view = model.data.todoView
        let shown = TodoPart.allCases.filter { view.shows($0) && sections.has($0) }
        if shown.isEmpty {
            ContentUnavailableView {
                Label("Nothing to show", systemImage: "eye.slash")
            } description: {
                Text(view.hidden.isEmpty ? "Everything is done." : "Some sections are hidden.")
            } actions: {
                if !view.hidden.isEmpty {
                    Button("Show everything") { withAnimation(.smooth) { model.change { $0.todoView.hidden = [] } } }
                        .buttonStyle(MorphButtonStyle(kind: .tonal, height: 52)).frame(width: 220)
                }
            }
            .padding(.top, 60)
            .transition(.settle(reduceMotion))
        } else if shown.allSatisfy({ $0 == .upcoming || $0 == .done }) {
            Text("Nothing for today").foregroundStyle(Palette.soft).padding(.horizontal, 16).transition(.settle(reduceMotion))
        }
        if shown.contains(.today) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Reminders").sectionTitle().padding(.horizontal, 16)
                rows(sections.today)
            }
            .transition(.settle(reduceMotion))
        }
        if shown.contains(.folders) {
            VStack(spacing: 10) { ForEach(sections.folders) { FolderGroup(section: $0, openUpcoming: openUpcoming).transition(.settle(reduceMotion)) } }
                .transition(.settle(reduceMotion))
        }
        if shown.contains(.lists) { ForEach(sections.lists) { list in ListGroup(list: list).transition(.settle(reduceMotion)) } }
        if shown.contains(.upcoming) { UpcomingSection(items: sections.upcoming).id(TodoPart.upcoming).transition(.settle(reduceMotion)) }
        if shown.contains(.done) {
            VStack(alignment: .leading, spacing: 10) {
                FoldingTitle(title: "Done", count: sections.done.count, isOpen: model.showsDone) { model.showsDone.toggle() }.zIndex(1)
                if model.showsDone {
                    // Months of finished to-dos at once would hold the page up.
                    let isCut = sections.done.count > 30 && !showsAllDone
                    VStack(spacing: 10) {
                        rows(isCut ? Array(sections.done.prefix(20)) : sections.done)
                        if isCut {
                            Button("Show all \(sections.done.count)") { withAnimation(.smooth) { showsAllDone = true } }
                                .buttonStyle(MorphButtonStyle(kind: .tonal, height: 48))
                                .frame(width: 180)
                                .transition(.settle(reduceMotion))
                        }
                    }
                    .transition(.unfold(0, reduceMotion: reduceMotion))
                }
            }
            .transition(.settle(reduceMotion))
        }
    }

    private func rows(_ items: [TodoItem]) -> some View {
        VStack(spacing: 3) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                TodoRow(item: item, index: index, count: items.count).transition(.settle(reduceMotion))
            }
        }
    }
}

struct TodoRow: View {
    @Environment(AppModel.self) private var model
    let item: TodoItem
    let index: Int
    let count: Int
    /// Where it goes on its day, for a row outside its folder.
    var folder: TodoFolder?
    /// False under a heading that already names the day.
    var namesDay = true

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
                        if let folder {
                            Text("\(Image(systemName: folder.symbol)) \(folder.name)").font(.subheadline.weight(.medium)).foregroundStyle(folder.tint.ink)
                                .accessibilityLabel("In \(folder.name)")
                        }
                        if let detail { Text(detail).font(.subheadline).foregroundStyle(isLate ? Tint.pink.ink : Palette.soft) }
                    }
                    .opacity(item.isDone ? 0.65 : 1)
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading)
                .contentShape(.rect)
            }
            .buttonStyle(.press(0.98))
            .accessibilityHint("Opens it to make changes")
            Button { withAnimation(.smooth(duration: 0.3)) { model.toggle(item) } } label: {
                TickMark(on: item.isDone).frame(width: 52, height: 52).contentShape(.rect)
            }
            .buttonStyle(.press(0.8))
            .accessibilityLabel(item.isDone ? "Mark \(item.title) not done" : "Mark \(item.title) done")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 9)
        .tile(index, of: count, single: item.isDone)
        .opensPage(item.id.uuidString, fill: Palette.tile)
        .tracksPlace(of: item.id, in: model.trash)
        .sensoryFeedback(.success, trigger: item.isDone) { _, done in done }
        .contextMenu {
            Button("Edit", systemImage: "pencil") { model.sheet = .editTodo(item) }
            Button("Delete", systemImage: "trash", role: .destructive) { model.throwAway(item.id) }
        }
    }

    private var isLate: Bool {
        guard !item.isDone, let due = item.due else { return false }
        // Follows the clock, so a row turns late while you look at it.
        return item.hasTime ? due <= model.minute : due < model.calendar.startOfDay(for: model.minute)
    }

    private var detail: String? {
        guard let due = item.due else { return item.notes.isEmpty ? nil : item.notes }
        var parts: [String] = []
        if namesDay, !model.calendar.isDateInToday(due) {
            parts.append(model.calendar.isDateInTomorrow(due) ? "Tomorrow" : model.calendar.isDateInYesterday(due) ? "Yesterday"
                         : due.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
        }
        if item.hasTime { parts.append(due.formatted(date: .omitted, time: .shortened)) }
        if item.repeats != .never { parts.append(item.repeats.label(for: due, calendar: model.calendar)) }
        if parts.isEmpty { return namesDay ? "Today" : nil }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let list: TodoList

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { model.sheet = .editList(list) } label: {
                HStack(spacing: 10) {
                    Image(systemName: list.symbol).font(.body.weight(.semibold)).foregroundStyle(list.tint.ink).accessibilityHidden(true)
                    Text(list.name).sectionTitle().multilineTextAlignment(.leading)
                    Spacer()
                    Text(list.entries.isEmpty ? "Empty" : list.removesDone ? "\(list.entries.count - list.doneCount) left" : "\(list.doneCount) of \(list.entries.count)").font(.subheadline).foregroundStyle(Palette.soft).contentTransition(.numericText())
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 32)
                .contentShape(.rect)
            }
            .buttonStyle(.press(0.98))
            .accessibilityHint("Opens the list to make changes")
            .contextMenu {
                Button("Edit", systemImage: "pencil") { model.sheet = .editList(list) }
                Button("Delete list", systemImage: "trash", role: .destructive) { model.throwAway(list.id) }
            }
            .opensPage(list.id.uuidString, radius: 16)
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
                    .buttonStyle(.press(0.98))
                    .accessibilityAddTraits(entry.isDone ? .isSelected : [])
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity, removal: .scale(scale: 0.9).combined(with: .opacity)))
                }
                if list.entries.isEmpty {
                    Button("Add an item", systemImage: "plus") { model.sheet = .editList(list) }
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                        .tile()
                        .transition(.settle(reduceMotion))
                }
            }
        }
    }
}
