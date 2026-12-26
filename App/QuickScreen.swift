import SwiftUI
import DawnlineCore

/// Tasks for right now. Each has an end, and then it is gone. As calm as the to-do page: only a ring shows the time.
struct QuickScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    var body: some View {
        // It has nothing that is done and nothing ahead, so all of it is as light as it is outside.
        let isDawn = model.usesDawn(typeSize), isNight = isDawn && model.isDark, isSoft = isDawn && !isNight && scheme == .dark, tasks = model.quick
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // The round button is where the to-do page has its own.
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Quick").font(.largeTitle.weight(.bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                        Text("Gone when the time is up").foregroundStyle(Palette.soft)
                    }
                    .padding(.leading, 16)
                    .padding(.top, 12)
                    Spacer(minLength: 8)
                    GlassIconButton(title: "History", symbol: "clock.arrow.circlepath") { model.sheet = .quickHistory }
                        .opensPage("quickHistory", radius: 23)
                        .accessibilityIdentifier("quickHistory")
                }
                .padding(.trailing, 4)
                .padding(.top, 8)
                QuickStarter()
                // Without them nobody hears when the time is up.
                if model.notificationsBlocked {
                    HintCard(title: "Turn on notifications", text: "They are off, so the end of a task can't reach you", fill: Palette.tile) {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                    .transition(.settle(reduceMotion))
                }
                if tasks.isEmpty { nothing } else {
                    VStack(alignment: .leading, spacing: 10) {
                        PartTitle("Running", symbol: QuickTask.symbol, tint: .orange, id: "quick", count: tasks.count)
                        ForEach(tasks) { QuickRow(task: $0).transition(.settle(reduceMotion)) }
                    }
                    .transition(.settle(reduceMotion))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .coversStatusBar(isDeep: isSoft)
        .environment(\.colorScheme, isNight ? .dark : isDawn ? .light : scheme)
        .environment(\.cardGround, isNight ? .night : .page)
        .background {
            ZStack(alignment: .top) {
                if isNight { NightSky().transition(.opacity) } else if isSoft { DawnColors.softPage.overlay(alignment: .top) { SoftSky() }.transition(.opacity) } else if isDawn {
                    DawnColors.dayPage.overlay(alignment: .top) { LinearGradient(colors: [Palette.skyTop, DawnColors.dayPage], startPoint: .top, endPoint: .bottom).frame(height: 320) }.transition(.opacity)
                } else {
                    Palette.page.overlay(alignment: .top) { LinearGradient(colors: [Palette.skyTop, Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 320) }
                }
            }
            .ignoresSafeArea()
        }
        // One that was opened and is gone must not open the next time.
        .onDisappear { model.openQuick = nil }
    }

    private var nothing: some View {
        VStack(spacing: 5) {
            Image(systemName: QuickTask.symbol).font(.system(size: 40, weight: .light)).foregroundStyle(Palette.quietInk).padding(.bottom, 9).accessibilityHidden(true)
            Text("Nothing is running").font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
            Text("Tap a time to start one.").foregroundStyle(Palette.soft)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 64)
        .accessibilityElement(children: .combine)
        .transition(.settle(reduceMotion))
    }
}

/// What it is, if that matters, and one tap on a time. That starts it.
private struct QuickStarter: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var name = ""
    /// Counts up with every one that was started here.
    @State private var started = 0
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 14) {
                Badge(symbol: IconCatalog.match(name) ?? QuickTask.symbol, fill: Tint.orange.fill, ink: Tint.orange.ink)
                TextField("What is it?", text: $name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Palette.ink)
                    .focused($isTyping)
                    .submitLabel(.done)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("quickName")
            }
            .contentShape(.rect)
            .onTapGesture { isTyping = true }
            lengths
        }
        .padding(.horizontal, 14)
        .padding(.top, 11)
        .padding(.bottom, 11)
        .onOneCard()
        .sensoryFeedback(.success, trigger: started)
    }

    /// All in one row, or in several with large text.
    @ViewBuilder private var lengths: some View {
        if typeSize.isAccessibilitySize {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 0) { buttons }
        } else {
            HStack(spacing: 6) { buttons }
        }
    }

    @ViewBuilder private var buttons: some View {
        ForEach(QuickTask.lengths, id: \.self) { minutes in
            Button { start(minutes) } label: { CardChip(title: "\(minutes) min", fills: true) }
                .buttonStyle(.press(0.93))
                .accessibilityLabel("Start \(minutes) minutes")
                .accessibilityIdentifier("quick \(minutes)")
        }
        Button {
            isTyping = false
            model.sheet = .newQuick(name: name)
            name = ""
        } label: { CardChip(title: "More", fills: true, isQuiet: true, page: "newQuick more") }
            .buttonStyle(.press(0.93))
            .accessibilityLabel("More choices")
            .accessibilityIdentifier("quickMore")
    }

    private func start(_ minutes: Int) {
        isTyping = false
        withAnimation(.spring(duration: 0.45, bounce: 0.18)) { model.startQuick(name: name, minutes: minutes) }
        name = ""
        started += 1
    }
}

/// One that is running, like a to-do whose empty tick runs out.
private struct QuickRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.cardGround) private var ground
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: QuickTask

    var body: some View {
        // Once a second, right when its clock changes.
        TimelineView(.periodic(from: task.start, by: 1)) { time in card(at: time.date) }
            .onOneCard()
            .contextMenu {
                Button("Edit", systemImage: "pencil") { model.sheet = .editQuick(task) }
                Button("Stop", systemImage: "trash", role: .destructive) { model.removeQuick(task.id) }
            }
            .opensPage(task.id.uuidString, fill: Palette.tile)
    }

    private func card(at now: Date) -> some View {
        let isOver = task.isOver(at: now), isDone = model.quickDone.contains(task.id), isOpen = (model.openQuick == task.id || isOver) && !isDone
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button {
                    withAnimation(.spring(duration: 0.45, bounce: 0.18)) { model.openQuick = model.openQuick == task.id ? nil : task.id }
                } label: { face(at: now, isOver: isOver) }
                    .buttonStyle(.press(0.98))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(task.name)
                    .accessibilityValue(isOver ? "Time is up" : "\(QuickTask.clock(task.remaining(at: now))) left, \(isOpen ? "open" : "closed")")
                    .accessibilityHint(isOpen ? "Hides its buttons" : "Shows its buttons")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("quick \(task.name)")
                Button { model.finishQuick(task.id) } label: {
                    QuickRing(part: task.part(at: now), isDone: isDone).frame(width: 52, height: 52).contentShape(.rect)
                }
                .buttonStyle(.press(0.8))
                .accessibilityLabel("Mark \(task.name) done")
            }
            .padding(.leading, 14)
            .padding(.trailing, 4)
            .padding(.vertical, 9)
            // Its buttons come out from behind this.
            .background(Palette.card(Palette.tile, on: ground))
            .zIndex(1)
            if isOpen { buttons(isOver: isOver).transition(.unfold(0, reduceMotion: reduceMotion)) }
        }
        .animation(.spring(duration: 0.45, bounce: 0.18), value: isOver)
        .sensoryFeedback(.warning, trigger: isOver) { _, over in over }
        .sensoryFeedback(.success, trigger: isDone) { _, done in done }
    }

    private func face(at now: Date, isOver: Bool) -> some View {
        let left = task.remaining(at: now), isLast = left <= 60
        return HStack(spacing: 14) {
            Badge(symbol: task.symbol, fill: Tint.orange.fill, ink: Tint.orange.ink)
            // Side by side, or below each other with large text.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { words(at: now, isOver: isOver).fixedSize(); Spacer(minLength: 0); clock(left, isLast: isLast) }
                HStack(spacing: 10) { words(at: now, isOver: isOver); Spacer(minLength: 0); clock(left, isLast: isLast).layoutPriority(1) }
                VStack(alignment: .leading, spacing: 2) { words(at: now, isOver: isOver); clock(left, isLast: isLast) }
            }
        }
        .multilineTextAlignment(.leading)
        // The rings stay in line at the edge, however wide the text is.
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private func words(at now: Date, isOver: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(task.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink).lineLimit(3)
            HStack(spacing: 6) {
                Text(isOver ? "Time is up" : "until \(task.end.formatted(date: .omitted, time: .shortened))").font(.subheadline)
                if task.rings(after: now).count > 1 { Image(systemName: "bell.fill").font(.caption2).accessibilityLabel("Reminds on the way") }
            }
            .foregroundStyle(isOver ? Tint.orange.ink : Palette.soft)
        }
    }

    private func clock(_ left: TimeInterval, isLast: Bool) -> some View {
        Text(QuickTask.clock(left)).font(.title3.weight(.medium)).monospacedDigit().foregroundStyle(isLast ? Tint.orange.ink : Palette.ink).lineLimit(1)
    }

    /// Below the name and in line with it, where there is room for that.
    private func buttons(isOver: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { choices(isOver: isOver) }.padding(.leading, 58)
            HStack(spacing: 8) { choices(isOver: isOver) }
            VStack(alignment: .leading, spacing: 0) { choices(isOver: isOver) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.bottom, 9)
    }

    @ViewBuilder private func choices(isOver: Bool) -> some View {
        Group {
            ForEach([1, 5], id: \.self) { minutes in
                Button { withAnimation(.spring(duration: 0.45, bounce: 0.18)) { model.extendQuick(task.id, byMinutes: minutes) } } label: { CardChip(title: "\(minutes) min", symbol: "plus") }
                    .buttonStyle(.press(0.95))
                    .accessibilityLabel(minutes == 1 ? "One more minute" : "\(minutes) more minutes")
                    .accessibilityIdentifier("more \(minutes) \(task.name)")
            }
            if !isOver {
                Button { model.sheet = .editQuick(task) } label: { CardChip(title: "Edit", symbol: "pencil") }
                    .buttonStyle(.press(0.95))
                    .accessibilityLabel("Edit \(task.name)")
            }
        }
    }
}

/// The empty tick of a quick task. Its ring runs out with the time.
private struct QuickRing: View {
    let part: Double
    let isDone: Bool

    var body: some View {
        ZStack {
            Circle().strokeBorder(Palette.quietInk.opacity(0.32), lineWidth: 2.5)
            Circle().inset(by: 1.25).trim(from: 0, to: part).stroke(Palette.line, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: part)
            TickMark(on: isDone).opacity(isDone ? 1 : 0)
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}
