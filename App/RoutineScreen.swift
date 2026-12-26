import SwiftUI
import DawnlineCore

struct RoutineScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The finished routine this page showed last. It stays there while the next one covers it.
    @State private var below: RoutineRun?

    private var going: RoutineRun? { model.isRunning ? model.run : nil }
    /// By day on a dark iPhone: a little softer.
    private var isVeiled: Bool { scheme == .dark && model.usesDawn(typeSize) && !model.isDark }

    /// One page all along. Only what is on it changes, so the sky stays and the sun can glide.
    /// With the dawn look, the running routine lies over it: night falls on this page, and lets it go again.
    var body: some View {
        let isDawn = model.usesDawn(typeSize), isInk = model.usesInk(typeSize), isCovered = (isDawn || isInk) && model.isRunning
        ZStack {
            page(model.run, going: isDawn || isInk ? nil : going, isCovered: isCovered)
                .environment(\.colorScheme, isDawn ? model.outside : scheme)
                .environment(\.cardGround, isDawn && model.isDark ? .night : .page)
                .accessibilityHidden(isCovered)
                .allowsHitTesting(!isCovered)
            if isDawn {
                if isVeiled { DawnColors.veil.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true).transition(.opacity) }
                DawnRunPage(run: going, isDone: model.isLastDone, isEvening: model.isEveningRun, isLamp: model.isLampRun(scheme))
            }
            if isInk { InkRunPage(run: going, isDone: model.isLastDone) }
        }
        .background { if isDawn { DrawingWarmUp() } else if isInk { LinesWarmUp() } }
        .onChange(of: model.run, initial: true) { _, run in if !model.isRunning { below = run } }
        // With the dawn look it is felt when the sun lands.
        .modifier(RunFeedback(run: model.run, feelsDone: !isDawn || reduceMotion))
    }

    /// `going` is a routine that is shown on the sky of the hour.
    private func page(_ run: RoutineRun?, going: RoutineRun?, isCovered: Bool) -> some View {
        // While it is covered nobody sees it change.
        let over = isCovered ? below : model.isRunning ? nil : run, change: AnyTransition = isCovered ? .identity : .swap(reduceMotion)
        return MorningPage(phase: model.sky.phase, isDeep: isVeiled) {
            ZStack {
                if let going { RunTop(run: going).transition(change) }
                else if let over { SummaryTop(run: over).id(over.endedAt).transition(change) }
                else { StartTop().transition(change) }
            }
            .covered(isCovered)
        } line: {
            // Ink has no sky and no sun.
            if !Appearance.shared.isInk { RoutineHorizon(run: going, sky: model.sky, isFull: over != nil || run == nil && model.routineResult != nil, isCalm: reduceMotion || TestSupport.isCalm)
                .background { if !isCovered { crystal(isUp: going == nil) } } }
        } bottom: {
            ZStack(alignment: .top) {
                if let going { RunBottom(run: going).transition(change) }
                else if let over { SummaryBottom(run: over).transition(change) }
                else { StartBottom().transition(change) }
            }
            .covered(isCovered)
        }
    }

    @ViewBuilder private func crystal(isUp: Bool) -> some View {
        let journey = model.data.journey
        if journey.stage == .dawnCrystal, !journey.hidesCrystal { SkyCrystal(crystal: journey.newest, isUp: isUp, isRight: model.sky.place < 0.5).transition(.opacity) }
    }
}

private extension View {
    /// Its words make room for those that come with the night. Hidden from outside, a page that scrolls would still be read out.
    func covered(_ isCovered: Bool) -> some View { opacity(isCovered ? 0 : 1).accessibilityHidden(isCovered) }
}

/// What can be felt while a routine runs.
private struct RunFeedback: ViewModifier {
    let run: RoutineRun?
    let feelsDone: Bool

    private var index: Int? { run?.index }
    private var isPaused: Bool { run?.isPaused ?? false }
    private var isResting: Bool { run?.isResting ?? false }
    private var count: Int { run?.finished.count ?? 0 }
    private var isDone: Bool {
        guard let run else { return false }
        return run.finished.contains(run.current.id)
    }

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(.impact(weight: .medium), trigger: index) { _, new in new != nil }
            .sensoryFeedback(.impact(weight: .light), trigger: isPaused)
            // A tap on Done has its own.
            .sensoryFeedback(.impact(weight: .medium), trigger: isResting) { _, new in new && !isDone }
            .sensoryFeedback(.success, trigger: count) { old, new in new > old && feelsDone }
    }
}

/// Sky above, ground below, the horizon between them. Scrolls only when the text is too large to fit.
struct MorningPage<Top: View, Line: View, Bottom: View>: View {
    @Environment(\.cardGround) private var ground
    let phase: Sky.Phase
    /// For a page of the day on a dark iPhone.
    var isDeep = false
    @ViewBuilder var top: Top
    @ViewBuilder var line: Line
    @ViewBuilder var bottom: Bottom

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    top
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .zIndex(1)
                    line
                    bottom
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                        .frame(maxWidth: .infinity)
                        .background(Palette.ground(on: ground))
                        // The ground goes on below, so no sky shows under it while the page grows or shrinks.
                        .background(alignment: .bottom) { Palette.ground(on: ground).frame(height: 1000).offset(y: 999) }
                }
                .frame(minHeight: geo.size.height)
            }
            .scrollsForRows()
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .coversStatusBar(isDeep: isDeep)
            .background {
                if Appearance.shared.isInk { Palette.page.ignoresSafeArea() } else { VStack(spacing: 0) {
                    SkyView(phase: phase)
                        .overlay { LinearGradient(stops: DawnColors.deepSky, startPoint: .top, endPoint: .bottom).opacity(isDeep ? 1 : 0) }
                    Palette.ground(on: ground).frame(height: geo.size.height * 0.2)
                }
                .ignoresSafeArea() }
            }
        }
        // The keyboard belongs to the editor on top; this page stays as it is behind it.
        .ignoresSafeArea(.keyboard)
    }
}

struct BigNumber: View {
    let text: String
    var size: CGFloat = 112
    var countsDown = true
    /// Ink writes its numbers thinner and larger.
    private var isInk: Bool { Appearance.shared.isInk }

    var body: some View {
        Text(text)
            .font(.system(size: isInk && size == 112 ? 126 : size, weight: isInk ? .thin : .light))
            .monospacedDigit()
            // Letters need more room between them than large numbers.
            .tracking(size < 80 ? -1.2 : -3)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundStyle(Palette.ink)
            .contentTransition(.numericText(countsDown: countsDown))
    }
}

// MARK: While it runs

private struct RunTop: View {
    let run: RoutineRun

    var body: some View {
        VStack(spacing: 0) {
            RunTopBar(run: run)
            Spacer(minLength: 8)
            RunTitle(run: run)
            Spacer(minLength: 8)
        }
    }
}

/// Ends or pauses the routine.
struct RunTopBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmsEnd = false
    let run: RoutineRun

    var body: some View {
        HStack {
            GlassIconButton(title: "End routine", symbol: "xmark") { confirmsEnd = true }
                .asks("End your routine?", when: $confirmsEnd) {
                    Button("End routine", role: .destructive) {
                        confirmsEnd = false
                        withAnimation(.smooth(duration: 0.5)) { model.closeRun() }
                    }
                    .accessibilityIdentifier("endRoutine")
                    Button("Keep going") { confirmsEnd = false }
                }
            Spacer(minLength: 8)
            EarChip()
            Spacer(minLength: 8)
            if !run.isPaused {
                GlassIconButton(title: "Pause", symbol: "pause.fill") { withAnimation(.smooth) { model.pauseRun() } }.transition(.pop(reduceMotion))
            }
        }
    }
}

/// What is running, and how much of its time is left.
struct RunTitle: View {
    /// On the sky of the hour, or on one side of the line between night and day.
    enum Place { case sky, ahead, done }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    let run: RoutineRun
    var place = Place.sky

    private var task: RoutineTask { run.current }

    private var caption: String {
        guard let next = run.next else { return "until your routine ends" }
        if run.timeUp != nil { return "Time's up for \(task.name). Next: \(next.name)" }
        return run.isResting || run.cooldown(after: task) == 0 ? "until \(next.name) starts" : "until your cooldown, then \(next.name)"
    }

    private var pausedCaption: String {
        let left = Self.clock(run.remaining(at: .now))
        return run.isResting ? "\(left) left of your cooldown" : "\(left) left for \(task.name)"
    }

    private var title: String { run.isPaused ? "Paused" : run.isResting ? "Cooldown" : task.name }

    private var symbol: String {
        if run.isPaused { return "pause.fill" }
        guard run.isResting else { return task.symbol }
        return run.finished.contains(task.id) ? "checkmark" : "cup.and.saucer.fill"
    }

    private var badge: (fill: Color, ink: Color) {
        switch place {
        case .sky: (Palette.ground.opacity(0.6), Palette.ink)
        case .ahead: (.white.opacity(scheme == .dark ? 0.12 : 0.7), Palette.ink)
        // Colour comes with the light.
        case .done where scheme == .light: run.isPaused || run.isResting ? (Tint.orange.fill, Tint.orange.ink) : (task.tint.fill, task.tint.ink)
        case .done: (.white.opacity(0.12), Palette.ink)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Very large text needs the room, so that Done stays above the tab bar.
            if !typeSize.isAccessibilitySize { Badge(symbol: symbol, size: 64, scalloped: true, fill: badge.fill, ink: badge.ink) }
            ZStack {
                Text(title)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .id("\(title) \(run.index)")
                    .transition(.swap(reduceMotion))
            }
            .padding(.top, 10)
            TimelineView(.periodic(from: run.pausedAt ?? run.startedAt, by: 1)) { context in
                // Counts up while paused, and down otherwise.
                let shown = run.isPaused ? run.pauseLength(at: context.date).rounded(.down) : run.remaining(at: context.date).rounded(.up)
                BigNumber(text: Self.clock(shown), countsDown: !run.isPaused)
                    .animation(reduceMotion || TestSupport.isCalm ? nil : .snappy(duration: 0.3), value: Int(shown))
                    .accessibilityLabel(Text("\(Duration.seconds(shown).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))) \(run.isPaused ? "paused" : caption)"))
                    .accessibilityAddTraits(.updatesFrequently)
                    .accessibilityIdentifier("timer")
            }
            ZStack {
                let text = run.isPaused ? pausedCaption : caption
                Text(text)
                    .font(.body)
                    .foregroundStyle(Palette.ink.opacity(place == .sky ? 0.8 : 0.9))
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(!run.isPaused)
                    .id(text)
                    .transition(.swap(reduceMotion))
            }
        }
    }

    static func clock(_ left: TimeInterval) -> String {
        let seconds = Int(left.rounded(.up))
        let end = String(format: "%02d", seconds % 60)
        return seconds < 3600 ? "\(seconds / 60):\(end)" : "\(seconds / 3600):" + String(format: "%02d", seconds / 60 % 60) + ":\(end)"
    }
}

private struct RunBottom: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let run: RoutineRun

    private var task: RoutineTask { run.current }

    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                if case .water(let bottleML, let goal) = task.kind {
                    WaterDrops(bottleML: bottleML, goal: goal).transition(.swap(reduceMotion))
                } else {
                    TaskDots(run: run).transition(.swap(reduceMotion))
                }
            }
            RunButtons(run: run)
        }
    }
}

/// Done, and the ways around it.
struct RunButtons: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let run: RoutineRun

    private var task: RoutineTask { run.current }

    var body: some View { ZStack { buttons } }

    @ViewBuilder private var buttons: some View {
        if run.isPaused {
            Button { withAnimation(.smooth) { model.resumeRun() } } label: { Label("Resume", systemImage: "play.fill") }
                .buttonStyle(MorphButtonStyle())
                .accessibilityIdentifier("resume")
                .transition(.swap(reduceMotion))
        } else if run.isResting {
            HStack(spacing: 8) {
                ZStack {
                    if run.timeUp == nil {
                        addMinute.transition(.swap(reduceMotion))
                    } else {
                        ConfirmButton(task: task).transition(.swap(reduceMotion))
                    }
                }
                Button("Start now") { withAnimation(.smooth) { model.startNext(after: task.id) } }
                    .buttonStyle(MorphButtonStyle(kind: run.timeUp == nil ? .main : .tonal))
                    .accessibilityLabel("Start \(run.next?.name ?? "") now")
                    .accessibilityIdentifier("startNext")
            }
            .transition(.swap(reduceMotion))
        } else {
            HStack(spacing: 8) {
                addMinute
                Button("Done") { withAnimation(.smooth) { model.finish(task.id) } }
                    .buttonStyle(MorphButtonStyle())
                    .accessibilityIdentifier("done")
                Button("Skip") { withAnimation(.smooth) { model.startNext(after: task.id) } }
                    .buttonStyle(MorphButtonStyle(kind: .tonal))
                    .frame(maxWidth: 104)
            }
            .transition(.swap(reduceMotion))
        }
    }
}

private extension RunButtons {
    var addMinute: some View {
        Button("+1 min") { withAnimation(.smooth) { model.addMinute(to: task.id) } }
            .buttonStyle(MorphButtonStyle(kind: .tonal))
            .accessibilityLabel("Add 1 minute")
            .frame(maxWidth: 104)
    }
}

/// For a task whose time ran out: nobody but the person knows whether it was done.
private struct ConfirmButton: View {
    @Environment(AppModel.self) private var model
    let task: RoutineTask

    var body: some View {
        Button("I did it") { withAnimation(.smooth) { model.finish(task.id) } }
            .buttonStyle(MorphButtonStyle())
            .accessibilityLabel("I did it: \(task.name)")
            .accessibilityIdentifier("confirm")
    }
}

/// The tasks around the current one: finished, now, and still to come.
private struct TaskDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let run: RoutineRun

    private var window: Range<Int> {
        let count = min(5, run.tasks.count)
        let first = min(max(0, run.index - 1), run.tasks.count - count)
        return first..<(first + count)
    }

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(window), id: \.self) { index in
                let task = run.tasks[index]
                let finished = run.finished.contains(task.id), now = index == run.index && !run.isResting && !run.isOver
                Badge(symbol: finished ? "checkmark" : task.symbol, size: 50, scalloped: finished || now, isChosen: now,
                      fill: now ? Palette.ink : finished ? Palette.tone : Palette.quiet,
                      ink: now ? Palette.onInk : finished ? Tint.orange.ink : Palette.quietInk)
                    .transition(.pop(reduceMotion))
            }
        }
        .animation(.smooth, value: window)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Task \(run.index + 1) of \(run.tasks.count), \(run.finished.count) done")
    }
}

// MARK: When it is over

/// The badge that says it is done. It turns into place.
private struct DoneBadge: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHere = TestSupport.isCalm
    /// The sun of the last task is on its way, and becomes this badge.
    let awaitsSun: Bool

    var body: some View {
        let isSet = isHere || reduceMotion
        Badge(symbol: "checkmark", size: 64, scalloped: isSet, fill: Palette.ground.opacity(0.6), ink: Palette.ink)
            .rotationEffect(.degrees(isSet || awaitsSun ? 0 : -80))
            .scaleEffect(isSet ? 1 : 0.5)
            .opacity(isSet || !awaitsSun ? 1 : 0)
            .onAppear { withAnimation(awaitsSun ? .spring(duration: 0.6, bounce: 0.45).delay(SunLeap.landing - 0.06) : .spring(duration: 0.8, bounce: 0.4).delay(0.15)) { isHere = true } }
            .onGeometryChange(for: CGPoint.self) { CGPoint(x: $0.frame(in: .global).midX, y: $0.frame(in: .global).midY) } action: { model.badgeSpot = Spot(Double($0.x), Double($0.y)) }
    }
}

private struct SummaryTop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let run: RoutineRun

    /// It was done just now, so its sun is still in the air.
    private var awaitsSun: Bool { model.usesDawn(typeSize) && run.finished.contains(run.current.id) && run.endedAt.map { Date.now.timeIntervalSince($0) < 1.2 } ?? false }

    private var title: LocalizedStringKey {
        run.finished.isEmpty ? "Routine ended" : run.finished.count == run.tasks.count ? "Routine complete" : "Done for today"
    }

    var body: some View {
        VStack(spacing: 4) {
            Spacer(minLength: 24)
            DoneBadge(awaitsSun: awaitsSun)
            Text(title).font(.title.weight(.semibold)).foregroundStyle(Palette.ink).padding(.top, 8).accessibilityAddTraits(.isHeader)
            BigNumber(text: "\(run.finished.count) of \(run.tasks.count)", size: 84).animation(.snappy(duration: 0.3), value: run.finished.count)
            Text(run.timeUp == nil ? (run.tasks.count == 1 ? "task finished" : "tasks finished") : "Time's up for \(run.current.name)").foregroundStyle(Palette.ink.opacity(0.8))
            Spacer(minLength: 96)
        }
        // "I did it", said only now: no sun is left to land.
        .sensoryFeedback(.success, trigger: run.finished.count) { old, new in new > old && model.usesDawn(typeSize) && !reduceMotion }
    }
}

private struct SummaryBottom: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let run: RoutineRun

    var body: some View {
        VStack(spacing: 24) {
            TaskDots(run: run)
            HStack(spacing: 8) {
                ZStack {
                    if run.timeUp == nil {
                        Button("Start again") { withAnimation(.smooth(duration: 0.5)) { model.leaveResult(startsAgain: true) } }
                            .buttonStyle(MorphButtonStyle(kind: .tonal))
                            .transition(.swap(reduceMotion))
                    } else {
                        ConfirmButton(task: run.current).transition(.swap(reduceMotion))
                    }
                }
                Button("Close") { withAnimation(.smooth(duration: 0.5)) { model.leaveResult() } }.buttonStyle(MorphButtonStyle(kind: run.timeUp == nil ? .main : .tonal))
            }
        }
    }
}

// MARK: Before it starts

private struct StartTop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var result: RoutineResult? { model.routineResult }

    var body: some View {
        if Appearance.shared.isInk { InkStartTop(title: title, summary: summary) } else { usual }
    }

    private var usual: some View {
        VStack(spacing: 6) {
            HStack {
                if model.data.usesProfiles { ProfileMenu().transition(.pop(reduceMotion)) }
                Spacer()
                GlassIconButton(title: "Settings", symbol: "gearshape.fill") { model.sheet = .settings }.opensPage("settings", radius: 23)
            }
            Spacer(minLength: 40)
            if result != nil {
                Badge(symbol: "checkmark", size: 64, scalloped: true, fill: Palette.ground.opacity(0.6), ink: Palette.ink).padding(.bottom, 4).transition(.pop(reduceMotion))
            }
            Text(title)
                .multilineTextAlignment(.center)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Palette.ink)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
            Text(summary).font(.title3).foregroundStyle(Palette.ink.opacity(0.8)).multilineTextAlignment(.center).contentTransition(.numericText())
            Spacer(minLength: 96)
        }
    }

    private var title: LocalizedStringKey {
        if let result {
            if model.hasSeveralRoutines, result.isComplete { return "\(model.todaysRoutine.name) complete" }
            return result.isComplete ? "Routine complete" : "Done for today"
        }
        switch model.dayPart {
        case .morning: return "Good morning"
        case .afternoon: return "Good afternoon"
        case .evening: return "Good evening"
        }
    }

    private var summary: String {
        if let result {
            guard result.isComplete else { return ["\(result.finished) of \(result.total) \(result.total == 1 ? "task" : "tasks") finished", model.nextRoutine].compactMap(\.self).joined(separator: ". ") }
            let rest = switch model.dayPart {
            case .morning: "Enjoy your morning."
            case .afternoon: "Enjoy your afternoon."
            case .evening: "Enjoy your evening."
            }
            return (result.total == 1 ? "Your task is done. " : "All \(result.total) tasks are done. ") + (model.nextRoutine ?? rest)
        }
        let tasks = model.todaysTasks
        guard !tasks.isEmpty else { return "Nothing planned for today" }
        let hasBreaks = tasks.dropLast().contains { model.data.cooldown(after: $0) > 0 }
        return "\(tasks.count) \(tasks.count == 1 ? "task" : "tasks"), \(model.data.minutes(of: tasks)) min\(hasBreaks ? " with cooldowns" : "")"
    }
}

private struct StartBottom: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    /// The order of the tasks is being changed.
    @State private var isMoving = false

    private var isDone: Bool { model.routineResult != nil }
    /// A further routine has its start time on its own page.
    private var asksForTime: Bool { !model.hasSeveralRoutines && !model.data.morning.reminds || model.openPage == "startTime" }
    private func water(in tasks: [RoutineTask]) -> (bottleML: Int, goal: Int)? {
        for task in tasks { if case .water(let bottleML, let goal) = task.kind { return (bottleML, goal) } }
        return nil
    }

    var body: some View {
        let routine = model.todaysRoutine, tasks = model.todaysTasks, today = Set(tasks.map(\.id)), others = model.data.tasks(in: routine.id).filter { !today.contains($0.id) }
        VStack(alignment: .leading, spacing: 28) {
            ZStack {
                if tasks.isEmpty {
                    Button("Add a task") { model.sheet = .newTask }.buttonStyle(MorphButtonStyle()).transition(.swap(reduceMotion))
                } else {
                    Button(isDone ? "Start again" : "Start") { withAnimation(.smooth(duration: 0.5)) { model.startRoutine() } }
                        .buttonStyle(MorphButtonStyle(kind: isDone ? .tonal : .main))
                        // The strongest thing on the page. It steps back while a card is open, or its ends would stick out beside it.
                        .opacity(model.openTask == nil ? 1 : 0.3)
                        // In Ink this button becomes the line that falls down.
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.startFrame = $0 }
                        .accessibilityIdentifier("start")
                        // On its way out of the screen it fades, or it would be a dark smear behind the clock.
                        .visualEffect { content, place in
                            let top = Double(place.frame(in: .global).minY)
                            return content.opacity(min(1, max(0, (top - 24) / 38)))
                        }
                        .transition(.swap(reduceMotion))
                }
            }
            if model.hasSeveralRoutines { RoutineLine().transition(.settle(reduceMotion)) }
            if asksForTime || model.notificationsBlocked || water(in: tasks) != nil || model.data.trackedTask != nil {
                VStack(spacing: 12) {
                    if let track = model.data.track, let task = model.data.trackedTask {
                        TrackRow(task: task, track: track) { model.openTracking(among: tasks, from: $0) }.transition(.settle(reduceMotion))
                    }
                    if asksForTime {
                        HintCard(title: "Set a start time", text: "Be told when your routine starts") { model.sheet = .startTime }.opensPage("startTime").transition(.settle(reduceMotion))
                    } else if model.notificationsBlocked {
                        HintCard(title: "Turn on notifications", text: "They are off, so your start time can't reach you") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        }
                        .transition(.settle(reduceMotion))
                    }
                    if let water = water(in: tasks) { WaterCard(bottleML: water.bottleML, goal: water.goal).transition(.settle(reduceMotion)) }
                }
                .transition(.settle(reduceMotion))
            }
            // Each routine has its own list. One takes the place of the other.
            ZStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 28) {
                    if !tasks.isEmpty { list(of: tasks, canMove: tasks.count > 1 || others.count > 1).transition(.settle(reduceMotion)) }
                    if !others.isEmpty { OtherDays(tasks: others, isMoving: isMoving).transition(.settle(reduceMotion)) }
                }
                .id(routine.id)
                .transition(.swap(reduceMotion))
            }
            if !model.hasSeveralRoutines, !tasks.isEmpty || !others.isEmpty { AddRoutineRow().transition(.settle(reduceMotion)) }
            if !model.events.isEmpty { EventList().transition(.settle(reduceMotion)) }
            if model.data.suggestsPresets { PresetSuggestions().transition(.settle(reduceMotion)) }
        }
        .padding(.bottom, 8)
        .onChange(of: model.isRunning) { isMoving = false }
        .onChange(of: routine.id) { isMoving = false }
    }

    private func list(of tasks: [RoutineTask], canMove: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TasksTitle(isMoving: $isMoving, canMove: canMove, track: { model.openTracking(among: tasks, from: $0) })
            RoutineFlow(tasks: tasks, routine: model.todaysRoutine.id, isMoving: isMoving) { model.open($0, among: tasks, from: $1) }
        }
    }
}

/// What the same routine has on other weekdays. Closed until someone wants to change it.
private struct OtherDays: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    let tasks: [RoutineTask]
    let isMoving: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FoldingTitle(title: "Other days", count: tasks.count, isOpen: isOpen, inset: 0) { isOpen.toggle() }.zIndex(1)
            if isOpen {
                RoutineFlow(tasks: tasks, routine: model.todaysRoutine.id, isMoving: isMoving, showsDays: true) { model.open($0, among: tasks, from: $1) }
                    .transition(.unfold(0, reduceMotion: reduceMotion))
            }
        }
    }
}

extension RoutineTask {
    var tint: Tint { if case .water = kind { .blue } else { .orange } }
}
