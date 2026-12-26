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
        let hasSky = model.usesDawn(typeSize), tasks = model.quick
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // The round button is where the to-do page has its own.
                HStack(alignment: .top) {
                    PageTitle(title: "Quick", note: Text("Gone when the time is up"), isOnDay: hasSky && !model.isDark)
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
                        ForEach(tasks) { task in
                            Group { if Appearance.shared.isInk { InkQuickRow(task: task) } else { QuickRow(task: task) } }.transition(.settle(reduceMotion))
                        }
                    }
                    .transition(.settle(reduceMotion))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .coversStatusBar(isDeep: hasSky && scheme == .dark && !model.isDark)
        .environment(\.colorScheme, hasSky ? model.outside : scheme)
        .environment(\.cardGround, hasSky && model.isDark ? .night : .page)
        .background {
            ZStack {
                if hasSky { HourSky(isSoft: scheme == .dark) } else {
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

/// A quick task in Ink. The line below it is its time, and gets shorter until that is up.
private struct InkQuickRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: QuickTask

    var body: some View {
        // Once a second, right when its clock changes.
        TimelineView(.periodic(from: task.start, by: 1)) { time in row(at: time.date) }
            .onOneCard()
            .contextMenu {
                Button("Edit", systemImage: "pencil") { model.sheet = .editQuick(task) }
                Button("Stop", systemImage: "trash", role: .destructive) { model.removeQuick(task.id) }
            }
            .opensPage(task.id.uuidString, fill: Palette.tile)
    }

    private func row(at now: Date) -> some View {
        let isOver = task.isOver(at: now), isDone = model.quickDone.contains(task.id), isOpen = (model.openQuick == task.id || isOver) && !isDone, left = task.remaining(at: now)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { model.finishQuick(task.id) } label: { TickMark(on: isDone).frame(width: 52, height: 56).contentShape(.rect) }
                    .buttonStyle(.press(0.8))
                    .accessibilityLabel("Mark \(task.name) done")
                Button {
                    withAnimation(.spring(duration: 0.45, bounce: 0.18)) { model.openQuick = model.openQuick == task.id ? nil : task.id }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            PennedName(name: task.name, isDone: isDone).font(.body.weight(.medium)).lineLimit(3)
                            if isOver { Text("Time is up").font(.subheadline).foregroundStyle(Palette.soft) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if task.rings(after: now).count > 1 { Image(systemName: "bell").font(.footnote).foregroundStyle(Palette.soft).accessibilityLabel("Reminds on the way") }
                        Text(QuickTask.clock(left)).font(.system(size: 34, weight: .thin)).monospacedDigit().foregroundStyle(isDone ? Palette.quietInk : Palette.ink).lineLimit(1).minimumScaleFactor(0.5).layoutPriority(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .contentShape(.rect)
                }
                .buttonStyle(.press(0.98))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(task.name)
                .accessibilityValue(isOver ? "Time is up" : "\(QuickTask.clock(left)) left, \(isOpen ? "open" : "closed")")
                .accessibilityHint(isOpen ? "Hides its buttons" : "Shows its buttons")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("quick \(task.name)")
            }
            .padding(.trailing, 14)
            .background(Palette.tile)
            .zIndex(1)
            if isOpen { QuickChoices(task: task, isOver: isOver).transition(.unfold(0, reduceMotion: reduceMotion)) }
            line(isDone ? 0 : task.part(at: now), isDone: isDone)
        }
        .animation(.spring(duration: 0.45, bounce: 0.18), value: isOver)
        .sensoryFeedback(.warning, trigger: isOver) { _, over in over }
        .sensoryFeedback(.success, trigger: isDone) { _, done in done }
    }

    private func line(_ part: Double, isDone: Bool) -> some View {
        Palette.hairline.frame(height: 3).overlay(alignment: .leading) {
            Palette.tick.scaleEffect(x: part, anchor: .leading).animation(isDone ? .easeInOut(duration: 0.24) : .linear(duration: 1), value: part)
        }
        .clipShape(.capsule)
        .padding(.leading, 52).padding(.trailing, 16).padding(.bottom, 13)
        .accessibilityHidden(true)
    }
}

/// A length to tap, as one large number. Without one it is for all the others.
private struct InkLength: View {
    let minutes: Int?

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                if let minutes { Text("\(minutes)").font(.system(size: 50, weight: .thin)).monospacedDigit().tracking(-1.5) } else { Image(systemName: "ellipsis").font(.system(size: 24, weight: .light)) }
            }
            .frame(height: 54)
            Text(minutes == nil ? "More" : "min").font(.footnote.weight(.medium)).foregroundStyle(Palette.soft)
        }
        .foregroundStyle(Palette.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }
}

/// More time for a quick task, or everything about it.
private struct QuickChoices: View {
    @Environment(AppModel.self) private var model
    let task: QuickTask
    let isOver: Bool

    /// Below the name and in line with it, where there is room for that.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { choices }.padding(.leading, Appearance.shared.isInk ? 38 : 58)
            HStack(spacing: 8) { choices }
            VStack(alignment: .leading, spacing: 0) { choices }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.bottom, 9)
    }

    @ViewBuilder private var choices: some View {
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

/// What it is, if that matters, and one tap on a time. That starts it.
private struct QuickStarter: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var name = ""
    /// Counts up with every one that was started here.
    @State private var started = 0
    @FocusState private var isTyping: Bool

    var body: some View {
        if Appearance.shared.isInk { inInk } else { usual }
    }

    /// A line to write on, and large numbers to tap.
    private var inInk: some View {
        VStack(spacing: 18) {
            TextField("What is it?", text: $name)
                .font(.title2.weight(.medium))
                .foregroundStyle(Palette.ink)
                .focused($isTyping)
                .submitLabel(.done)
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) { Palette.ink.frame(height: 1.2).opacity(isTyping || !name.isEmpty ? 1 : 0.32).animation(.smooth(duration: 0.25), value: isTyping) }
                .accessibilityIdentifier("quickName")
            lengths
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .onOneCard()
        .sensoryFeedback(.success, trigger: started)
    }

    private var usual: some View {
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
            Button { start(minutes) } label: { if Appearance.shared.isInk { InkLength(minutes: minutes) } else { CardChip(title: "\(minutes) min", fills: true) } }
                .buttonStyle(.press(0.93))
                .accessibilityLabel("Start \(minutes) minutes")
                .accessibilityIdentifier("quick \(minutes)")
        }
        Button {
            isTyping = false
            model.sheet = .newQuick(name: name)
            name = ""
        } label: {
            if Appearance.shared.isInk { InkLength(minutes: nil).background { Color.clear.opensPage("newQuick more", radius: 20) } } else { CardChip(title: "More", fills: true, isQuiet: true, page: "newQuick more") }
        }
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
            if isOpen { QuickChoices(task: task, isOver: isOver).transition(.unfold(0, reduceMotion: reduceMotion)) }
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
