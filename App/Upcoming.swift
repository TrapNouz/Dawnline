import SwiftUI
import DawnlineCore

/// The title of a part of a page: what it is, and how much is in it.
struct PartTitle: View {
    let title: LocalizedStringKey
    let symbol: String
    let tint: Tint
    let id: String
    let count: Int
    /// On the card of a folder it is small, below a thin line.
    var isInside = false
    /// When the next one is.
    var next: String?
    /// Says that nothing in it has a folder.
    var saysNoFolder = false
    /// Nil when it can't be closed.
    var isOpen: Bool?

    init(_ title: LocalizedStringKey, symbol: String, tint: Tint, id: String, count: Int) {
        (self.title, self.symbol, self.tint, self.id, self.count) = (title, symbol, tint, id, count)
    }

    init(part: TodoPart, count: Int, isInside: Bool = false, next: String? = nil, saysNoFolder: Bool = false, isOpen: Bool? = nil) {
        self.init(part.title, symbol: part.symbol, tint: part.tint, id: part.rawValue, count: count)
        (self.isInside, self.next, self.saysNoFolder, self.isOpen) = (isInside, next, saysNoFolder, isOpen)
    }

    var body: some View {
        HStack(spacing: 10) {
            // Side by side, or below each other with large text.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 9) { name; tag; Spacer(minLength: 8); when }
                VStack(alignment: .leading, spacing: 4) { name; tag; when }
            }
            // All of the width. With a second space beside it, it would only get half.
            .frame(maxWidth: .infinity, alignment: .leading)
            if let isOpen {
                Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).rotationEffect(.degrees(isOpen ? 180 : 0))
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
        .padding(.horizontal, isInside ? 18 : 16)
        .padding(.top, isInside ? 11 : 0)
        .padding(.bottom, isInside ? 5 : 0)
        .frame(minHeight: isInside ? nil : 32)
        .overlay(alignment: .top) { if isInside { Palette.hairline.frame(height: 1).padding(.horizontal, 18) } }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(count > 0 ? "\(count)" : "")
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("\(isInside ? "inside" : "title") \(id)")
    }

    private var name: some View {
        HStack(spacing: isInside ? 7 : 9) {
            Image(systemName: symbol).font((isInside ? Font.footnote : .body).weight(.semibold)).foregroundStyle(tint.ink)
            Text(title).font(isInside ? .subheadline.weight(.semibold) : .title2.weight(.bold)).foregroundStyle(Palette.ink)
            if count > 0 { Text("\(count)").font((isInside ? Font.subheadline : .title3).weight(.semibold)).foregroundStyle(Palette.soft).contentTransition(.numericText()) }
        }
        // Smaller only when the largest text does not fit the width. It comes before everything beside it, or the number would be squeezed to nothing.
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
    }

    @ViewBuilder private var tag: some View { if saysNoFolder { FolderTag(id: nil) } }
    @ViewBuilder private var when: some View { if let next { Text(next).font(.subheadline).foregroundStyle(Palette.soft).lineLimit(1).transition(.opacity) } }
}

/// All that comes later, day by day. Closed until someone wants to look ahead.
/// It is on the page once, for everything, or in each folder for those who want that.
struct UpcomingSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.cardGround) private var ground
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let items: [TodoItem]
    /// The folder it is in.
    var folder: TodoFolder?

    private var isOpen: Bool { folder?.opensUpcoming ?? model.data.todoView.opensUpcoming }
    /// What is still to do. One that is ticked ahead of time stays until tomorrow.
    private var left: [TodoItem] { items.filter { !$0.isDone } }
    private var next: Date { (left.first ?? items.first)?.due ?? model.today }
    private var saysNoFolder: Bool { folder == nil && model.data.todoView.upcomingIsInFolders && model.data.showsTag(of: nil) }

    var body: some View {
        VStack(spacing: 0) {
            if folder == nil {
                title.zIndex(1)
                VStack(spacing: 0) { days }.onOneCard().padding(.top, isOpen ? 10 : 0)
            } else {
                title.background(Palette.card(Palette.tile, on: ground)).zIndex(1)
                days
            }
        }
        .risesWhenOpened(isOpen)
        .sensoryFeedback(.selection, trigger: isOpen)
    }

    private var title: some View {
        Button { withAnimation(.spring(duration: 0.45, bounce: 0.18)) { model.toggleUpcoming(in: folder?.id) } } label: {
            PartTitle(part: .upcoming, count: left.count, isInside: folder != nil, next: isOpen ? nil : nextDay, saysNoFolder: saysNoFolder, isOpen: isOpen)
        }
        .buttonStyle(.press(0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(folder.map { "Upcoming in \($0.name)" } ?? (saysNoFolder ? "Upcoming in no folder" : "Upcoming"))
        .accessibilityValue("\(detail), \(isOpen ? "open" : "closed")")
        .accessibilityHint(isOpen ? "Closes it" : "Shows what comes later")
        .accessibilityAddTraits([.isButton, .isHeader])
        .accessibilityIdentifier(folder.map { "upcoming \($0.name)" } ?? "upcoming")
    }

    @ViewBuilder private var days: some View {
        if isOpen {
            let days = UpcomingDay.make(items, calendar: model.calendar)
            // Each of them stands here itself, or they would only fade in together.
            ForEach(Array(days.enumerated()), id: \.element.id) { place, day in
                DayGroup(day: day, first: days[..<place].reduce(0) { $0 + $1.items.count }, count: items.count, isLast: place == days.count - 1, isAway: folder == nil)
                    .padding(.top, place == 0 && folder == nil ? 6 : 0)
                    .padding(.bottom, place == days.count - 1 ? 6 : 0)
                    .transition(.unfold(place, reduceMotion: reduceMotion))
            }
        }
    }

    private var name: UpcomingDay.Name { UpcomingDay.name(of: next, now: model.today, calendar: model.calendar) }

    private var nextDay: String {
        guard !left.isEmpty else { return "All done" }
        return switch name {
        case .tomorrow: "Tomorrow"
        case .weekday: next.formatted(.dateTime.weekday(.wide))
        case .date: next.formatted(.dateTime.month(.abbreviated).day())
        case .dateWithYear: next.formatted(.dateTime.month(.abbreviated).day().year())
        }
    }

    /// How many there are and when the next one is. Not which one, because it isn't for today.
    private var detail: String {
        guard !left.isEmpty else { return "All done" }
        let day = name == .tomorrow ? "tomorrow" : "on \(nextDay)"
        return left.count == 1 ? "1 task, \(day)" : "\(left.count) tasks, next \(day)"
    }
}

/// One day: its date on the left, and beside it what it brings.
private struct DayGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let day: UpcomingDay
    /// Its place among all the rows of the card.
    let first: Int
    let count: Int
    let isLast: Bool
    let isAway: Bool
    /// How high a date is.
    @ScaledMetric(relativeTo: .title2) private var dateHeight = 41.0

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        layout {
            date
            VStack(spacing: 0) {
                ForEach(Array(day.items.enumerated()), id: \.element.id) { index, item in
                    TodoRow(item: item, index: first + index, count: count, namesDay: false, isInside: true, isAway: isAway).transition(.settle(reduceMotion))
                }
            }
        }
        // The days hang together on a thin line.
        .background(alignment: .topLeading) {
            if !isLast, !isLarge, !hasYear { Capsule().fill(Tint.violet.ink.opacity(0.3)).frame(width: 2).padding(.leading, 33).padding(.top, dateHeight + 15).padding(.bottom, -5).accessibilityHidden(true) }
        }
    }

    private var name: UpcomingDay.Name { UpcomingDay.name(of: day.day, now: model.today, calendar: model.calendar) }
    private var hasYear: Bool { name == .dateWithYear }

    private var date: some View {
        Group { if typeSize.isAccessibilitySize { line } else { block } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(day.day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .accessibilityAddTraits(.isHeader)
    }

    /// Above its rows, where large text leaves no room beside them.
    private var line: some View {
        let short = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day()
        return Text(day.day.formatted(hasYear ? short.year() : short)).font(.headline).foregroundStyle(Tint.violet.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.top, 12)
    }

    /// The weekday for the week ahead, and the month for what is further away.
    private var block: some View {
        let top = switch name {
        case .tomorrow, .weekday: day.day.formatted(.dateTime.weekday(.abbreviated))
        case .date, .dateWithYear: day.day.formatted(.dateTime.month(.abbreviated))
        }
        return VStack(spacing: 0) {
            Text(top.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Tint.violet.ink)
            Text(day.day.formatted(.dateTime.day())).font(.title2.weight(.semibold)).monospacedDigit().foregroundStyle(Palette.ink)
            if hasYear { Text(day.day.formatted(.dateTime.year())).font(.caption2).foregroundStyle(Palette.soft) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(width: 48)
        // Only smaller where a word is too wide. In a folder it was squeezed from above as well.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 10)
        .padding(.top, 8)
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
            // Without folders all of it is in one place anyway.
            if !model.data.folders.isEmpty, model.data.todoView.shows(.upcoming) {
                Section {
                    Toggle(isOn: Binding(get: { model.data.todoView.keepsUpcomingInFolders }, set: { on in
                        withAnimation(.smooth) { model.change { $0.todoView.keepsUpcomingInFolders = on } }
                    })) { Label("Upcoming inside folders", systemImage: "calendar.badge.clock") }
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
                .font(.system(size: Appearance.shared.isInk ? 21 : 17, weight: Appearance.shared.isInk ? .light : .semibold))
                .foregroundStyle(hidden.isEmpty ? Palette.ink : Palette.tick)
                .frame(width: 46, height: 46)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .modifier(RoundGlass())
        .accessibilityLabel("Choose sections")
        .accessibilityValue(hidden.isEmpty ? "" : "\(hidden.count) hidden")
        .accessibilityIdentifier("sectionMenu")
    }
}

extension TodoPart {
    var title: LocalizedStringKey {
        switch self {
        case .today: "Tasks"
        case .folders: "Folders"
        case .lists: "Lists"
        case .upcoming: "Upcoming"
        case .done: "Done"
        }
    }

    var symbol: String {
        switch self {
        case .today: "checkmark.circle"
        case .folders: "folder"
        case .lists: "list.bullet"
        case .upcoming: "calendar"
        case .done: "checkmark.circle.fill"
        }
    }

    /// The same colour wherever it is named.
    var tint: Tint {
        switch self {
        case .today: .orange
        case .folders: .blue
        case .lists: .green
        case .upcoming: .violet
        case .done: .gray
        }
    }
}
