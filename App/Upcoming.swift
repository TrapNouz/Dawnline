import SwiftUI
import DawnlineCore

/// To-dos for later days, as a folder of their own: in the folder they belong to, or on the page when they have none.
/// Closed until someone wants to look ahead.
struct UpcomingFolder: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.cardGround) private var ground
    let items: [TodoItem]
    /// The folder it is in.
    var folder: TodoFolder?
    /// Its place among the rows of that folder.
    var index = 0
    var count = 1

    private var isOpen: Bool { folder?.opensUpcoming ?? model.data.todoView.opensUpcoming }
    /// What is still to do. One that is ticked ahead of time stays until tomorrow.
    private var left: [TodoItem] { items.filter { !$0.isDone } }
    private var next: Date { (left.first ?? items.first)?.due ?? model.today }

    var body: some View {
        let groups = UpcomingGroup.make(items, now: model.today, calendar: model.calendar)
        VStack(alignment: .leading, spacing: 0) {
            header.background(Palette.card(Palette.tile, on: ground)).zIndex(1)
            if isOpen {
                // Each of them stands here itself, or they would only fade in together.
                ForEach(Array(groups.enumerated()), id: \.element.id) { place, group in
                    section(group)
                        .padding(.top, place == 0 ? 3 : 14)
                        .padding(.bottom, place == groups.count - 1 ? 8 : 0)
                        .transition(.unfold(place, reduceMotion: reduceMotion))
                }
            }
        }
        .tile(index, of: count, line: 72)
        .clipShape(CornerShape(corners.card(index, of: count)))
        .risesWhenOpened(isOpen)
        .sensoryFeedback(.selection, trigger: isOpen)
    }

    private var header: some View {
        Button { withAnimation(.spring(duration: 0.45, bounce: 0.18)) { model.toggleUpcoming(in: folder?.id) } } label: {
            HStack(spacing: 14) {
                DaySheet(top: sheetTop, day: next.formatted(.dateTime.day()), tint: folder?.tint ?? .orange)
                VStack(alignment: .leading, spacing: 2) {
                    // Says which folder it belongs to, and is smaller than that folder. It must never look like a folder beside it.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { name; tag }
                        VStack(alignment: .leading, spacing: 4) { name; tag }
                    }
                    Text(detail).font(.subheadline).foregroundStyle(Palette.soft).contentTransition(.numericText()).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                // Above the ticks of the rows.
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Palette.quietInk)
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .frame(width: 52)
            }
            .multilineTextAlignment(.leading)
            .padding(.leading, 14)
            .padding(.trailing, 4)
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(folder.map { "Upcoming in \($0.name)" } ?? (model.data.todoView.gathersUpcoming || !model.data.showsTag(of: nil) ? "Upcoming" : "Upcoming in no folder"))
        .accessibilityValue("\(detail), \(isOpen ? "open" : "closed")")
        .accessibilityHint(isOpen ? "Closes it" : "Shows what comes later")
        .accessibilityAddTraits([.isButton, .isHeader])
        .accessibilityIdentifier(folder.map { "upcoming \($0.name)" } ?? "upcoming")
    }

    private var name: some View { Text("Upcoming").font((folder == nil ? Font.title3 : .body).weight(.semibold)).foregroundStyle(Palette.ink) }
    /// Those that are gathered from all folders say it themselves.
    @ViewBuilder private var tag: some View { if folder != nil || !model.data.todoView.gathersUpcoming { FolderTag(id: folder?.id) } }

    private func section(_ group: UpcomingGroup) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title(group.when)).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.soft).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
            Rows(isInside: true) {
                ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                    TodoRow(item: item, index: index, count: group.items.count, namesDay: !isOneDay(group.when), isInside: true, isAway: folder == nil)
                        .transition(.settle(reduceMotion))
                }
            }
        }
        .padding(.horizontal, 8)
    }

    private var day: UpcomingGroup.DayName { UpcomingGroup.name(of: next, now: model.today, calendar: model.calendar) }

    /// How many there are and when the next one is. Not which one, because it isn't for today.
    private var detail: String {
        guard !left.isEmpty else { return "All done" }
        let day = switch self.day {
        case .tomorrow: "tomorrow"
        case .weekday: "on \(next.formatted(.dateTime.weekday(.wide)))"
        case .date: "on \(next.formatted(.dateTime.month(.abbreviated).day()))"
        case .dateWithYear: "on \(next.formatted(.dateTime.month(.abbreviated).day().year()))"
        }
        return left.count == 1 ? "1 task, \(day)" : "\(left.count) tasks, next \(day)"
    }

    private var sheetTop: String {
        switch day {
        case .tomorrow, .weekday: next.formatted(.dateTime.weekday(.abbreviated))
        case .date, .dateWithYear: next.formatted(.dateTime.month(.abbreviated))
        }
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

/// A small calendar page with the day that comes next, so Upcoming never looks like a folder someone made.
private struct DaySheet: View {
    @Environment(\.corners) private var corners
    @Environment(\.cardGround) private var ground
    let top: String
    let day: String
    let tint: Tint

    var body: some View {
        VStack(spacing: 0) {
            Text(top.uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(tint.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity)
                .frame(height: 15)
                .background(tint.fill)
            Text(day)
                .font(.system(size: 19, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 44, height: 44)
        .background(Palette.card(Palette.sheet, on: ground))
        .clipShape(CornerShape(corners.square(44)))
        .overlay { CornerShape(corners.square(44)).strokeBorder(Palette.ink.opacity(0.12), lineWidth: 1) }
        .accessibilityHidden(true)
    }
}

/// Tells the page where it is once it opened, so the page can move up and show what came out.
struct RisesWhenOpened: ViewModifier {
    /// The name of everything on the page, whose places stay the same while it scrolls.
    nonisolated static let page = "page"
    private final class Place {
        var frame = CGRect.zero
        /// When it last became higher.
        var grew = ContinuousClock.now - .seconds(60)
    }

    @Environment(AppModel.self) private var model
    let isOpen: Bool
    @State private var place = Place()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.page)) } action: { new in
                if new.height > place.frame.height + 1 { place.grew = .now }
                place.frame = new
            }
            .onChange(of: isOpen) {
                guard isOpen else { return }
                let start = ContinuousClock.now
                Task {
                    // The new height is known once the page has been laid out again. With a lot in it that can take a while, and with the old height the page would stay where it is.
                    var height: CGFloat
                    repeat {
                        height = place.frame.height
                        try? await Task.sleep(for: .milliseconds(30))
                    } while (place.grew < start - .milliseconds(100) || place.frame.height != height) && .now - start < .seconds(1)
                    model.opened = place.frame
                }
            }
    }
}

extension View {
    func risesWhenOpened(_ isOpen: Bool) -> some View { modifier(RisesWhenOpened(isOpen: isOpen)) }
}

/// A section title that opens and closes what is under it.
struct FoldingTitle: View {
    let title: LocalizedStringKey
    let count: Int
    let isOpen: Bool
    var inset: CGFloat = 16
    let toggle: () -> Void

    var body: some View {
        Button { withAnimation(.spring(duration: 0.45, bounce: 0.18)) { toggle() } } label: {
            HStack {
                Text(title).sectionTitle()
                Text("\(count)").foregroundStyle(Palette.soft).contentTransition(.numericText())
                Spacer()
                Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .padding(.horizontal, inset)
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
            // For planning ahead across folders. Without folders they are all in one place anyway.
            if !model.data.folders.isEmpty, model.data.todoView.shows(.upcoming) {
                Section {
                    Toggle(isOn: Binding(get: { model.data.todoView.gathersUpcoming }, set: { on in
                        withAnimation(.smooth) { model.change { $0.todoView.gathersUpcoming = on } }
                    })) { Label("All upcoming in one place", systemImage: "calendar.badge.clock") }
                }
            }
            if !model.data.folders.isEmpty {
                Section {
                    Toggle(isOn: Binding(get: { model.data.todoView.showsTags }, set: { on in
                        withAnimation(.smooth) { model.change { $0.todoView.showsTags = on } }
                    })) { Label("Folder tags", systemImage: "tag") }
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(hidden.isEmpty ? Palette.ink : Palette.tick)
                .frame(width: 46, height: 46)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onGlass(in: .circle)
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
