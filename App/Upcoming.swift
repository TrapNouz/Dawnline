import SwiftUI
import DawnlineCore

/// To-dos for later days, by day. Closed until someone wants to look ahead.
struct UpcomingSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let items: [TodoItem]

    var body: some View {
        let isOpen = model.data.todoView.opensUpcoming
        VStack(alignment: .leading, spacing: 10) {
            FoldingTitle(title: "Upcoming", count: items.count { !$0.isDone }, isOpen: isOpen) { model.change { $0.todoView.opensUpcoming.toggle() } }
                .zIndex(1)
            if isOpen {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(Array(UpcomingGroup.make(items, now: .now, calendar: model.calendar).enumerated()), id: \.element.id) { place, group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(title(group.when)).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.soft).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
                            VStack(spacing: 3) {
                                ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                                    TodoRow(item: item, index: index, count: group.items.count,
                                            folder: item.folderID.flatMap { id in model.data.folders.first { $0.id == id } }, namesDay: !isOneDay(group.when))
                                        .transition(.settle(reduceMotion))
                                }
                            }
                        }
                        .transition(.unfold(place, reduceMotion: reduceMotion))
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: isOpen)
    }

    private func isOneDay(_ when: UpcomingGroup.When) -> Bool {
        switch when {
        case .tomorrow, .day: true
        case .nextWeek, .laterThisMonth, .month: false
        }
    }

    private func title(_ when: UpcomingGroup.When) -> String {
        switch when {
        case .tomorrow: String(localized: "Tomorrow")
        case .day(let day): day.formatted(.dateTime.weekday(.wide))
        case .nextWeek: String(localized: "Next week")
        case .laterThisMonth: String(localized: "Later this month")
        case .month(let month):
            model.calendar.isDate(month, equalTo: model.today, toGranularity: .year) ? month.formatted(.dateTime.month(.wide)) : month.formatted(.dateTime.month(.wide).year())
        }
    }
}

/// A section title that opens and closes what is under it.
struct FoldingTitle: View {
    let title: LocalizedStringKey
    let count: Int
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        Button { withAnimation(.spring(duration: 0.45, bounce: 0.18)) { toggle() } } label: {
            HStack {
                Text(title).sectionTitle()
                Text("\(count)").foregroundStyle(Palette.soft).contentTransition(.numericText())
                Spacer()
                Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(count), \(isOpen ? "open" : "closed")")
        .accessibilityAddTraits([.isButton, .isHeader])
    }
}

/// Chooses what the to-do page shows.
struct SectionMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let hidden = model.data.todoView.hidden
        Menu {
            Section("Show") {
                ForEach(TodoPart.allCases, id: \.self) { part in
                    Toggle(isOn: Binding(get: { model.data.todoView.shows(part) }, set: { on in
                        withAnimation(.smooth) { model.change { $0.todoView.show(part, on) } }
                    })) { Label(part.title, systemImage: part.symbol) }
                }
            }
            .menuActionDismissBehavior(.disabled)
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(hidden.isEmpty ? Palette.ink : Palette.tick)
                .frame(width: 46, height: 46)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Choose sections")
        .accessibilityValue(hidden.isEmpty ? "" : "\(hidden.count) hidden")
        .accessibilityIdentifier("sectionMenu")
    }
}

extension TodoPart {
    var title: LocalizedStringKey {
        switch self {
        case .today: "Reminders"
        case .folders: "Folders"
        case .lists: "Lists"
        case .upcoming: "Upcoming"
        case .done: "Done"
        }
    }

    var symbol: String {
        switch self {
        case .today: "bell"
        case .folders: "folder"
        case .lists: "checklist"
        case .upcoming: "calendar"
        case .done: "checkmark.circle"
        }
    }
}
