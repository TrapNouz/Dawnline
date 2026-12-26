import SwiftUI
import DawnlineCore

/// A task that was tapped, and those to slide through from there.
struct OpenTask: Equatable {
    let id: UUID
    let ids: [UUID]
    /// How far down the screen its row is. The card comes from there.
    let y: CGFloat
    /// To take the time of a task, instead of changing it.
    var tracks = false
}

extension View {
    /// Lets the cards of a routine come up over this page. It stays to be seen behind them, only a touch out of focus.
    /// `ground` covers what lies behind the strip and the tick, on a page that has nothing there for the tab bar.
    func showsCards(_ open: Binding<OpenTask?>, ground: Color? = nil) -> some View { modifier(CardsOverPage(open: open, ground: ground)) }
}

private struct CardsOverPage: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var isPlain
    @Binding var open: OpenTask?
    let ground: Color?

    func body(content: Content) -> some View {
        let isOpen = open != nil
        content
            .blur(radius: isOpen && !isPlain ? 2.2 : 0)
            // A little closer, so that the soft edge of the blur lies outside of the screen.
            .scaleEffect(isOpen && !reduceMotion ? 1.02 : 1)
            .overlay { TaskDeckLayer(open: $open, ground: ground) }
    }
}

/// The cards, while a task is open.
struct TaskDeckLayer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var isPlain
    @Environment(\.colorScheme) private var scheme
    @Binding var open: OpenTask?
    let ground: Color?

    var body: some View {
        ZStack {
            if let open {
                // Hardly darker, so that the page can still be seen.
                (isPlain ? Palette.page.opacity(0.95) : Color.black.opacity(scheme == .dark ? 0.14 : 0.07))
                    .overlay(alignment: .bottom) {
                        if let ground { LinearGradient(colors: [ground.opacity(0), ground.opacity(0.9), ground], startPoint: .top, endPoint: .bottom).frame(height: 170) }
                    }
                    .ignoresSafeArea()
                    .onTapGesture(perform: close)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                TaskDeck(start: open, close: close)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: AnyTransition(FromRow(y: open.y)), removal: .scale(scale: 0.92).combined(with: .offset(y: 40)).combined(with: .opacity)))
                    .zIndex(1)
            }
        }
        .tint(Palette.tick)
    }

    private func close() { withAnimation(.smooth(duration: 0.32)) { open = nil } }

    static let opening = Animation.spring(duration: 0.5, bounce: 0.2)
}

/// Grows out of the row that was tapped.
private struct FromRow: Transition {
    let y: CGFloat

    func body(content: Content, phase: TransitionPhase) -> some View {
        let isHere = phase.isIdentity, y = y
        content.visualEffect { effect, geo in
            let height = geo.size.height, down = height > 0 ? (y - geo.frame(in: .global).minY) / height : 0.5
            return effect.scaleEffect(isHere ? 1 : 0.55, anchor: UnitPoint(x: 0.5, y: down)).opacity(isHere ? 1 : 0)
        }
    }
}

/// The tasks of a routine as cards. Slide to the next one, or tap it in the strip below. Changes are kept at once.
private struct TaskDeck: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let close: () -> Void
    /// Those it was opened with. A task that no longer belongs to today must not vanish while it is being changed.
    private let ids: [UUID]
    private let first: UUID
    private let tracks: Bool
    /// The card in the middle. Nil until the cards are laid out: iOS doesn't scroll to one before that.
    @State private var scrolledTo: UUID?
    @State private var isTyping = false
    @Namespace private var stripSpace

    init(start: OpenTask, close: @escaping () -> Void) {
        self.close = close
        ids = start.ids
        first = start.id
        tracks = start.tracks
    }

    private var current: UUID { scrolledTo ?? first }
    /// While the time of a task is taken, there is only that one.
    private var isAlone: Bool { tracks && model.data.track.map { ids.contains($0.task) } ?? false }

    var body: some View {
        let byID = Dictionary(model.data.tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let tasks = ids.compactMap { byID[$0] }, place = tasks.firstIndex { $0.id == current } ?? 0
        GeometryReader { geo in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                cards(tasks, place, room: max(200, geo.size.height - (isTyping ? 20 : 96)))
                Spacer(minLength: 0)
                if !isTyping { bar(tasks).transition(.opacity) }
            }
            .frame(maxWidth: .infinity)
        }
        .animation(.smooth(duration: 0.25), value: isTyping)
        .animation(.smooth(duration: 0.35), value: isAlone)
        .task { if scrolledTo == nil { scrolledTo = first } }
        .sensoryFeedback(.selection, trigger: current)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private func cards(_ tasks: [RoutineTask], _ place: Int, room: CGFloat) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                    card(task, at: index, among: tasks, room: room, isNear: abs(index - place) <= 1)
                        .modifier(CardTilt())
                        .accessibilityHidden(index != place)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, tasks.count > 1 ? 34 : 24, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        // All cards are equally wide, so this is exactly the one that was tapped.
        .defaultScrollAnchor(UnitPoint(x: tasks.count > 1 ? CGFloat(place) / CGFloat(tasks.count - 1) : 0.5, y: 0.5), for: .initialOffset)
        .scrollPosition(id: $scrolledTo, anchor: .center)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .scrollDisabled(tasks.count < 2 || isAlone)
    }

    /// Only the cards that can come into view are built.
    private func card(_ task: RoutineTask, at index: Int, among tasks: [RoutineTask], room: CGFloat, isNear: Bool) -> some View {
        ZStack {
            if isNear {
                let isFront = task.id == current
                Group {
                    if tracks {
                        TrackCard(task: task, place: index + 1, count: tasks.count, room: room)
                    } else {
                        TaskCard(task: task, place: index + 1, count: tasks.count, room: room, isTyping: $isTyping) { delete(task, among: tasks) }
                    }
                }
                .allowsHitTesting(isFront)
                .opacity(isAlone && !isFront ? 0 : 1)
                // A tap on the edge of the next card brings it here, instead of changing something on it.
                if !isFront, !isAlone { Color.clear.contentShape(.rect).onTapGesture { go(to: task.id) } }
            } else {
                Color.clear.frame(height: 300)
            }
        }
        .containerRelativeFrame(.horizontal)
    }

    /// Lies where the tab bar is: the tasks instead of the tabs, and the tick instead of the plus.
    private func bar(_ tasks: [RoutineTask]) -> some View {
        HStack(spacing: 12) {
            if tasks.count > 1, !isAlone {
                ScrollViewReader { scroller in
                    ViewThatFits(in: .horizontal) {
                        strip(tasks)
                        ScrollView(.horizontal) { strip(tasks) }
                            .scrollIndicators(.hidden)
                            .onAppear { scroller.scrollTo(current, anchor: .center) }
                            .onChange(of: current) { withAnimation(.smooth(duration: 0.3)) { scroller.scrollTo(current, anchor: .center) } }
                    }
                }
                .clipShape(.capsule)
                .onGlass(in: .capsule, reacts: false)
                .transition(.settle(reduceMotion))
            }
            Spacer(minLength: 0)
            Button(action: close) {
                // A tick would look like the end of the task whose time is running. This only puts its card away.
                Image(systemName: isAlone ? "chevron.down" : tracks ? "xmark" : "checkmark")
                    .font(.system(size: 22, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(Palette.onInk)
                    .frame(width: 62, height: 62)
                    .background(Palette.ink, in: CornerShape(corners.square(62)))
                    .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                    .contentShape(.rect)
            }
            .buttonStyle(.press(0.9))
            .accessibilityLabel(tracks ? "Close" : "Done")
            .accessibilityIdentifier("closeTasks")
        }
        .padding(.horizontal, BottomBar.margin)
        .padding(.bottom, 6)
    }

    private func strip(_ tasks: [RoutineTask]) -> some View {
        HStack(spacing: 2) {
            ForEach(tasks) { task in
                let on = task.id == current
                Button { go(to: task.id) } label: {
                    Image(systemName: task.symbol)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(on ? Palette.onInk : Palette.ink)
                        .frame(width: 46, height: 46)
                        // One badge that glides from task to task.
                        .background { if on { ScallopShape(amount: 1).fill(Palette.ink).matchedGeometryEffect(id: "current", in: stripSpace) } }
                        .contentShape(.rect)
                }
                .buttonStyle(.press(0.88))
                .accessibilityLabel(task.name)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("strip \(task.name)")
                .id(task.id)
            }
        }
        .padding(7)
        .animation(reduceMotion ? nil : .smooth(duration: 0.32), value: current)
    }

    private func go(to id: UUID) { withAnimation(.smooth(duration: 0.4)) { scrolledTo = id } }

    private func delete(_ task: RoutineTask, among tasks: [RoutineTask]) {
        let place = tasks.firstIndex { $0.id == task.id } ?? 0
        let next = place + 1 < tasks.count ? tasks[place + 1] : place > 0 ? tasks[place - 1] : nil
        if next == nil { close() }
        withAnimation(.smooth(duration: 0.35)) {
            if let next { scrolledTo = next.id }
            model.change { $0.tasks.removeAll { $0.id == task.id } }
        }
    }
}

/// A card at the side is a little smaller, turned away and darker. It comes forward while it slides in.
private struct CardTilt: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        // Never see-through: the page behind it would mix with what is on the card.
        let isFlat = reduceMotion, shade = scheme == .dark ? -0.03 : -0.07
        content.scrollTransition(axis: .horizontal) { card, phase in
            let side = max(-1.0, min(1.0, phase.value)), away = abs(side)
            let size: CGFloat = isFlat ? 1 : 1 - 0.09 * away, turn: Double = isFlat ? 0 : -9 * side
            // Its near edge stays where it is, so that it can be seen beside the one in the middle.
            let edge: UnitPoint = side > 0 ? .leading : .trailing
            return card.scaleEffect(size, anchor: edge).rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), anchor: edge, perspective: 0.5).brightness(shade * away)
        }
    }
}

extension View {
    /// The big card a task lies on, with the first light at its top.
    func onDeckCard() -> some View { modifier(DeckCard()) }
}

private struct DeckCard: ViewModifier {
    @Environment(\.corners) private var corners
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = CornerShape(corners.card().scaled(1.6))
        content
            .background {
                Palette.page.overlay(alignment: .top) { LinearGradient(colors: [Palette.dawnTop, Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 230) }
            }
            .clipShape(shape)
            // On a dark page, black on black would have no edge.
            .overlay { shape.strokeBorder(Appearance.shared.isInk ? Palette.ink.opacity(0.3) : .white.opacity(scheme == .dark ? 0.13 : 0), lineWidth: 1).allowsHitTesting(false) }
            .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.24), radius: 24, y: 10)
    }
}

/// Everything about one task, on one card.
private struct TaskCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: RoutineTask
    let place: Int
    let count: Int
    /// How high it can be. What doesn't fit scrolls.
    let room: CGFloat
    @Binding var isTyping: Bool
    let delete: () -> Void

    @State private var name: String
    @State private var icon: AutoIcon
    @State private var height: CGFloat = 480
    @State private var showsIcons = false
    @State private var confirmsDelete = false
    @FocusState private var isNaming: Bool

    init(task: RoutineTask, place: Int, count: Int, room: CGFloat, isTyping: Binding<Bool>, delete: @escaping () -> Void) {
        (self.task, self.place, self.count, self.room, self.delete) = (task, place, count, room, delete)
        _isTyping = isTyping
        _name = State(initialValue: task.name)
        _icon = State(initialValue: AutoIcon(symbol: task.symbol, name: task.name, fallback: Self.fallback(task)))
    }

    private static func fallback(_ task: RoutineTask) -> String { if case .water = task.kind { "drop.fill" } else { "sun.max.fill" } }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var routine: UUID { task.profileID ?? RoutineProfile.mainID }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                steps
                CooldownChips(seconds: Binding(get: { model.data.cooldown(after: task) }, set: { new in model.change { $0.setCooldown(new, after: task.id) } }),
                              note: place == count && count > 1 ? "This is your last task, so nothing waits after it for now." : nil)
                // A task without a day would never come again, so the last one stays.
                WeekdayPicker(weekdays: Binding(get: { task.weekdays }, set: { new in if !new.isEmpty { change { $0.weekdays = new } } }))
            }
            .padding(16)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .frame(height: min(height, room))
        .onDeckCard()
        .animation(.smooth(duration: 0.3), value: task.kind)
        .sheet(isPresented: $showsIcons) { IconLibrary(chosen: icon.symbol) { icon.pick($0) }.tint(Palette.tick) }
        .onChange(of: isNaming) {
            isTyping = isNaming
            if !isNaming { keepName() }
        }
        .onChange(of: name) { icon.update(name: name, fallback: Self.fallback(task)) }
        .onChange(of: icon) { change { $0.symbol = icon.symbol } }
        // From another app, such as Obsidian.
        .onChange(of: task.name) { if !isNaming { name = task.name } }
        .task(id: name) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { keepName(isFinal: false) }
        }
        .onDisappear { keepName() }
    }

    private func change(_ edit: (inout RoutineTask) -> Void) {
        model.change { data in if let index = data.tasks.firstIndex(where: { $0.id == task.id }) { edit(&data.tasks[index]) } }
    }

    /// An empty name is not kept. The old one comes back when the keyboard goes.
    private func keepName(isFinal: Bool = true) {
        if trimmed.isEmpty { if isFinal { name = task.name } } else if trimmed != task.name { change { $0.name = trimmed } }
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(place) of \(count)").font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Palette.soft).padding(.leading, 6).accessibilityIdentifier("cardPlace")
                Spacer()
                more
            }
            .frame(height: 36)
            Button { showsIcons = true } label: {
                Badge(symbol: icon.symbol, size: 88, scalloped: true, fill: task.tint.fill, ink: task.tint.ink)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.ink).frame(width: 28, height: 28).background(Palette.sheet, in: .circle)
                    }
            }
            .buttonStyle(.press(0.94))
            .padding(.top, -26)
            .accessibilityLabel("Change the icon")
            .accessibilityIdentifier("cardIcon")
            TextField("Task name", text: $name, axis: .vertical)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(1...3)
                .submitLabel(.done)
                .focused($isNaming)
                .accessibilityIdentifier("cardName")
                .onChange(of: name) { _, new in
                    guard new.contains("\n") else { return }
                    name = new.replacingOccurrences(of: "\n", with: "")
                    isNaming = false
                }
        }
    }

    private var steps: some View {
        Rows {
            if case .water(let bottleML, let goal) = task.kind {
                StepRow(title: "Bottle size", value: "\(bottleML) ml", amount: Binding(get: { bottleML }, set: { new in change { $0.kind = .water(bottleML: new, goal: goal) } }), range: 100...1500, step: 50)
                    .tile(0, of: 3).transition(.settle(reduceMotion))
                StepRow(title: "Daily goal", value: goal == 1 ? "1 bottle" : "\(goal) bottles", amount: Binding(get: { goal }, set: { new in change { $0.kind = .water(bottleML: bottleML, goal: new) } }), range: 1...12)
                    .tile(1, of: 3).transition(.settle(reduceMotion))
            }
            LengthRow(length: Binding(get: { task.length }, set: { new in change { $0.length = new } }))
                .tile(isWater ? 2 : 0, of: isWater ? 3 : sign == nil ? 1 : 2)
            if let sign {
                HandsFreeRow(sign: sign, isOn: Binding(get: { task.isHandsFree }, set: { new in change { $0.isHandsFree = new } }))
                    .tile(1, of: 2).transition(.settle(reduceMotion))
            }
        }
    }

    /// Nil for a task that can't be heard.
    private var sign: SoundSign? { isWater ? nil : SoundSign.of(task.symbol) }

    private var isWater: Bool { if case .water = task.kind { true } else { false } }

    /// What is needed now and then.
    private var more: some View {
        Menu {
            Picker("Kind", selection: Binding(get: { isWater }, set: { new in if new != isWater { change { $0.kind = new ? .water(bottleML: 500, goal: 4) : .timed } } })) {
                Label("Timed task", systemImage: "timer").tag(false)
                Label("Water", systemImage: "drop").tag(true)
            }
            if model.data.allRoutines.count > 1 {
                Picker("Routine", systemImage: "sun.horizon", selection: Binding(get: { routine }, set: { new in change { $0.profileID = new == RoutineProfile.mainID ? nil : new } })) {
                    ForEach(model.data.allRoutines) { Text(model.data.fullName(of: $0)).tag($0.id) }
                }
                .pickerStyle(.menu)
            }
            if count > 1 {
                Button("Use this cooldown for all", systemImage: "cup.and.saucer") {
                    let seconds = model.data.cooldown(after: task)
                    model.change { $0.setCooldowns(seconds, in: routine) }
                }
            }
            Button("Delete task", systemImage: "trash", role: .destructive) { confirmsDelete = true }
        } label: {
            Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Palette.ink).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Options for \(task.name)")
        .accessibilityIdentifier("cardMenu")
        .confirmationDialog("Delete this task?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: delete)
        }
    }
}
