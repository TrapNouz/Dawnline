import SwiftUI
import DawnlineCore

struct TodoScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var position: ScrollPosition
    @State private var showsAllDone = false
    @State private var visible = 0.0
    /// How far the page can be moved.
    @State private var room = 0.0
    /// What the line has passed: nothing, the tab bar, or the clock as well.
    @State private var lit = 0
    @Namespace private var rowSpace

    /// The page from top to bottom. When everything is done, the line has gone past the top.
    private enum Part { case ahead, line, done }

    /// `start` is how far down the page was when it was last left.
    init(start: Double) { _position = State(initialValue: start > 1 ? ScrollPosition(y: start) : ScrollPosition(edge: .top)) }

    var body: some View {
        // Reading the day makes the page sort itself again at midnight.
        // All of it is read out here: inside the reader alone, a change can be missed.
        let today = model.today, opened = model.opened, land = model.land(scheme), flying = model.flying
        let hasSky = model.usesDawn(typeSize), isDawn = hasSky && !isEmpty, sections = TodoSections(model.data, now: .now, calendar: model.calendar, settling: model.settling, isDawn: isDawn)
        GeometryReader { geo in
            ScrollView {
                ZStack(alignment: .top) {
                    if isDawn {
                        nightAndDay(sections, today, geo, awaitsOne: !flying.isEmpty).transition(.opacity)
                    } else {
                        VStack(alignment: .leading, spacing: 26) {
                            header(today)
                            if isEmpty { nothing } else { content(sections, isDawn: false) }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                        .transition(.opacity)
                    }
                }
                .coordinateSpace(.named(RisesWhenOpened.page))
            }
            .scrollPosition($position)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { visible = $0 }
            .onChange(of: opened) { show(opened) }
            .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in model.todoScroll = y }
            .onScrollGeometryChange(for: Double.self) { $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom - $0.containerSize.height } action: { _, new in room = new }
            .scrollIndicators(.hidden)
            .coversStatusBar(isDeep: hasSky && land == .soft)
            .environment(\.colorScheme, hasSky ? model.outside : scheme)
            .background {
                ZStack {
                    if hasSky { HourSky(isSoft: scheme == .dark) } else {
                        Palette.page.overlay(alignment: .top) { LinearGradient(colors: [Palette.skyTop, Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 320) }
                    }
                }
                .ignoresSafeArea()
            }
        }
    }

    private func header(_ today: Date) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Today").font(.largeTitle.weight(.bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                Text(today.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.body).foregroundStyle(model.usesDawn(typeSize) && !model.isDark ? Palette.ink.opacity(0.85) : Palette.soft)
            }
            .padding(.leading, 16)
            .padding(.top, 12)
            Spacer(minLength: 8)
            if !isEmpty { SectionMenu().transition(.pop(reduceMotion)) }
        }
        .padding(.trailing, 4)
        .padding(.top, 8)
    }

    private var nothing: some View {
        ContentUnavailableView {
            Label("Nothing to do yet", systemImage: "checklist")
        } description: {
            Text("Add a task, a list or a folder.")
        } actions: {
            Button("Add a task") { model.sheet = .newTodo(folder: nil) }.buttonStyle(MorphButtonStyle(kind: .tonal, height: 52)).frame(width: 200)
        }
        .padding(.top, 60)
        .transition(.settle(reduceMotion))
    }

    // MARK: Night and day

    /// What is still to do lies under the sky of the hour, and what was done today in the light below the line. The line climbs with every tick.
    /// `awaitsOne` means that something is on its way down.
    private func nightAndDay(_ sections: TodoSections, _ today: Date, _ geo: GeometryProxy, awaitsOne: Bool) -> some View {
        let isDay = sections.isDay, land = model.land(scheme), bar = Double(geo.frame(in: .global).maxY) + 18
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(isDay ? [Part.line, .ahead, .done] : [.ahead, .line, .done], id: \.self) { part in
                switch part {
                case .ahead:
                    VStack(alignment: .leading, spacing: 26) {
                        header(today)
                        content(sections, isDawn: true)
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, maxHeight: isDay ? .infinity : nil, alignment: .topLeading)
                    .background(alignment: .top) {
                        // It comes once the light is up there, and goes at once.
                        if land == .soft { SoftSky().offset(y: -geo.safeAreaInsets.top).opacity(isDay ? 1 : 0).animation(.easeInOut(duration: isDay ? 0.5 : 0.2).delay(isDay ? 0.3 : 0), value: isDay) }
                    }
                    .environment(\.colorScheme, model.outside)
                    .environment(\.cardGround, model.isDark ? .night : .page)
                case .line:
                    DawnEdge(isDay: isDay, land: land, count: sections.finishedCount + sections.thrownAway)
                        .onGeometryChange(for: Int.self) { edge in
                            let y = Double(edge.frame(in: .global).maxY) - DawnEdge.foot
                            return y > bar ? 0 : y > 40 ? 1 : 2
                        } action: { now in
                            withAnimation(.smooth(duration: 0.3)) { (lit, model.barIsLit) = (now, now > 0 && !(isDay && model.isDark)) }
                        }
                        .zIndex(-1)
                case .done:
                    inTheLight(sections, awaitsOne: awaitsOne)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 20)
                        .environment(\.colorScheme, land.scheme)
                        .environment(\.cardGround, isDay && model.isDark ? .night : land.cards)
                }
            }
        }
        .frame(minHeight: geo.size.height, alignment: .top)
        .environment(\.rowSpace, reduceMotion ? nil : rowSpace)
        .environment(\.land, land)
    }

    /// What was done today, the last one first. Below it, folded, what was done before.
    private func inTheLight(_ sections: TodoSections, awaitsOne: Bool) -> some View {
        let showsOld = model.data.todoView.shows(.done) && !sections.done.isEmpty
        return VStack(alignment: .leading, spacing: 14) {
            if !sections.finished.isEmpty {
                Rows(awaitsFirst: !reduceMotion && awaitsOne) {
                    ForEach(Array(sections.finished.enumerated()), id: \.element.id) { index, item in
                        TodoRow(item: item, index: index, count: sections.finished.count, isAway: true).transition(.flight(reduceMotion))
                    }
                }
                .transition(.flight(reduceMotion))
            }
            ForEach(sections.finishedLists) { ListGroup(list: $0, flies: true, isFinished: true).transition(.settle(reduceMotion)) }
            if showsOld { finishedBefore(sections) }
        }
        .padding(.top, sections.finishedCount == 0 && !showsOld ? 0 : 6)
    }

    /// Moves the page up when what was opened goes on behind the tab bar.
    private func show(_ opened: CGRect?) {
        guard let opened else { return }
        model.opened = nil
        let start = model.todoScroll
        guard visible > 0, let y = Unfolding.scroll(top: opened.minY, bottom: opened.maxY, from: start, visible: visible) else { return }
        Task {
            // iOS moves a page only as far as it is long at that moment. At the end of the page that is not at all, until it has taken in what came out.
            for _ in 0..<40 where room < y - 1 { try? await Task.sleep(for: .milliseconds(25)) }
            for turn in 0..<3 {
                // A hair further each time, or it would be the same wish as before.
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.5)) { position.scrollTo(y: y + Double(turn) * 0.1) }
                try? await Task.sleep(for: .milliseconds(150))
                // It is on its way, or someone moves it by hand.
                if abs(model.todoScroll - start) > 1 { return }
            }
        }
    }

    private var isEmpty: Bool { !model.hasTodos }

    // MARK: What is on it

    @ViewBuilder private func content(_ sections: TodoSections, isDawn: Bool) -> some View {
        let view = model.data.todoView
        // With the dawn look, what was done before lies at the end of the page.
        let shown = TodoPart.allCases.filter { view.shows($0) && sections.has($0) && !(isDawn && $0 == .done) }
        if isDawn, sections.isDay {
            RisenSun(isEvening: model.dayPart == .evening || model.isDark && model.dayPart != .morning).frame(maxHeight: shown.isEmpty ? .infinity : nil).transition(.opacity)
        } else if shown.isEmpty, !isDawn || view.hidden.contains(where: sections.has) || sections.finishedCount == 0 {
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
                PartTitle(part: .today, count: sections.today.count { !$0.isDone })
                rows(sections.today)
            }
            .transition(.settle(reduceMotion))
        }
        if shown.contains(.folders) {
            VStack(alignment: .leading, spacing: 10) {
                PartTitle(part: .folders, count: sections.folders.count)
                ForEach(sections.folders) { FolderGroup(section: $0).transition(.settle(reduceMotion)) }
            }
            .transition(.settle(reduceMotion))
        }
        if shown.contains(.lists) {
            VStack(alignment: .leading, spacing: 10) {
                PartTitle(part: .lists, count: sections.lists.count)
                ForEach(sections.lists) { ListGroup(list: $0, flies: isDawn).transition(.settle(reduceMotion)) }
            }
            .transition(.settle(reduceMotion))
        }
        if shown.contains(.upcoming) { UpcomingSection(items: sections.upcoming).transition(.settle(reduceMotion)) }
        if shown.contains(.done) { finishedBefore(sections).transition(.settle(reduceMotion)) }
    }

    private func finishedBefore(_ sections: TodoSections) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.spring(duration: 0.45, bounce: 0.18)) { model.showsDone.toggle() } } label: {
                PartTitle(part: .done, count: sections.done.count, isOpen: model.showsDone).frame(minHeight: 44)
            }
            .buttonStyle(.press(0.98))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Done")
            .accessibilityValue("\(sections.done.count), \(model.showsDone ? "open" : "closed")")
            .accessibilityAddTraits([.isButton, .isHeader])
            .zIndex(1)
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
        .risesWhenOpened(model.showsDone)
    }

    private func rows(_ items: [TodoItem]) -> some View {
        Rows {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                TodoRow(item: item, index: index, count: items.count).transition(model.flying.contains(item.id) ? .flight(reduceMotion) : .settle(reduceMotion))
            }
        }
    }
}

/// Everything is done. The line has gone past the top, and left its sun in the sky.
private struct RisenSun: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isEvening: Bool
    @State private var since = Date.now
    @State private var isMoving = true

    var body: some View {
        VStack(spacing: 4) {
            TimelineView(.animation(paused: !isMoving)) { time in
                let passed = isMoving ? time.date.timeIntervalSince(since) - 0.3 : 9
                Canvas { context, size in
                    let middle = Spot(Double(size.width) / 2, Double(size.height) / 2), up = SunRise.height(at: passed)
                    guard up > 0 else { return }
                    context.paintGlow(0xFFC98A, at: middle, radius: 96, opacity: 0.75 * min(1, up))
                    context.paintSun(at: middle, radius: 36 * up)
                    context.paint(SunRise.marks(at: passed, around: middle, scale: 1.55))
                }
            }
            .frame(width: 192, height: 192)
            .accessibilityHidden(true)
            Text("All done").font(.title.weight(.bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Text(isEvening ? "Enjoy your evening." : "Enjoy your day.").foregroundStyle(Palette.soft)
        }
        .frame(maxWidth: .infinity)
        .task {
            guard !reduceMotion, !TestSupport.isCalm else { return isMoving = false }
            try? await Task.sleep(for: .seconds(2))
            isMoving = false
        }
    }
}

struct TodoRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.cardGround) private var ground
    @Environment(\.land) private var land
    @Environment(\.rowSpace) private var space
    let item: TodoItem
    let index: Int
    let count: Int
    /// False under a heading that already names the day.
    var namesDay = true
    /// On a card that holds more: in a folder, or in Upcoming.
    var isInside = false
    /// Outside of its folder: in the light, or among all that comes later.
    var isAway = false
    /// Only to look at: the same row in other colours, on top of the real one.
    var isPicture = false

    var body: some View {
        let isFlying = model.flying.contains(item.id)
        if isPicture { row(isAlone: true) } else {
            row(isAlone: isFlying)
                .shadow(color: .black.opacity(isFlying ? 0.3 : 0), radius: isFlying ? 14 : 0, y: isFlying ? 7 : 0)
                .opensPage(item.id.uuidString, fill: Palette.tile)
                // In the night, a tick turns its row to day. Then it goes there.
                .overlay { if ground == .night, item.isDone { lit.transition(.asymmetric(insertion: AnyTransition(FromTick()), removal: .opacity)) } }
                .flies(item.id, in: space)
                .zIndex(isFlying ? 1 : 0)
                .tracksPlace(of: item.id, in: model.trash)
                .sensoryFeedback(.success, trigger: item.isDone) { _, done in done }
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { model.sheet = .editTodo(item) }
                    MoveMenu(current: item.folderID) { model.move(item.id, to: $0) }
                    Button("Delete", systemImage: "trash", role: .destructive) { model.throwAway(item.id) }
                }
        }
    }

    private var lit: some View {
        TodoRow(item: item, index: 0, count: 1, namesDay: namesDay, isInside: isInside, isAway: isAway, isPicture: true)
            .environment(\.colorScheme, land.scheme)
            .environment(\.cardGround, land.cards)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// One that is alone has all its corners.
    private func row(isAlone: Bool) -> some View {
        HStack(spacing: isInside ? 6 : 14) {
            Button { model.sheet = .editTodo(item) } label: {
                HStack(spacing: isInside ? 16 : 14) {
                    Badge(symbol: item.symbol, size: isInside ? 40 : 44, scalloped: item.isDone, fill: item.tint.fill, ink: item.tint.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if item.priority != .none {
                                Text(String(repeating: "!", count: item.priority.rawValue)).foregroundStyle(Tint.orange.ink).fontWeight(.bold)
                                    .accessibilityLabel(item.priority.label)
                            }
                            // As high as it needs. Beside the tag it would be cut off with very large text.
                            Text(item.title).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.body.weight(.medium))
                        // Side by side, or below each other when that is too long.
                        if detail != nil || model.data.showsTag(of: item.folderID, isAway: isAway) {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 8) { tag; when }
                                VStack(alignment: .leading, spacing: 4) { tag; when }
                            }
                        }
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
                TickMark(on: item.isDone).frame(width: isInside ? 48 : 52, height: isInside ? 48 : 52).contentShape(.rect)
            }
            .buttonStyle(.press(0.8))
            .accessibilityLabel(item.isDone ? "Mark \(item.title) not done" : "Mark \(item.title) done")
        }
        .padding(.leading, isInside ? 10 : 14)
        .padding(.trailing, isInside ? 0 : 4)
        .padding(.vertical, isInside ? 6 : 9)
        .tile(isAlone ? 0 : index, of: isAlone ? 1 : count, isDone: item.isDone, isInside: isInside, isLifted: isAlone && !isPicture, line: isInside ? 66 : 72)
    }

    private var tag: some View { FolderTag(id: item.folderID, isAway: isAway) }
    @ViewBuilder private var when: some View {
        if let detail { Text(detail).font(.subheadline).foregroundStyle(isLate ? Tint.pink.ink : Palette.soft).fixedSize(horizontal: false, vertical: true) }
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

/// The light spreads over a row from its tick.
private struct FromTick: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        let isOpen = phase.isIdentity
        content.mask {
            GeometryReader { geo in
                let size = geo.size.width * 2.1
                Circle().frame(width: size, height: size).scaleEffect(isOpen ? 1 : 0.02).position(x: geo.size.width - 30, y: geo.size.height / 2)
            }
        }
    }
}

extension View {
    /// The same row in the night and in the day is one row that flies from one to the other.
    @ViewBuilder func flies(_ id: UUID, in space: Namespace.ID?) -> some View {
        if let space { matchedGeometryEffect(id: id, in: space) } else { self }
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
