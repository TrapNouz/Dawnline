import SwiftUI
import DawnlineCore

struct RoutineScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// One page all along. Only what is on it changes, so the sky stays and the sun can glide.
    var body: some View {
        let run = model.run, going = run.flatMap { $0.isOver ? nil : $0 }
        MorningPage(phase: model.sky.phase) {
            ZStack {
                if let going { RunTop(run: going).transition(.swap(reduceMotion)) }
                else if let run { SummaryTop(run: run).transition(.swap(reduceMotion)) }
                else { StartTop().transition(.swap(reduceMotion)) }
            }
        } line: {
            RoutineHorizon(run: going, sky: model.sky, isFull: run?.isOver ?? (model.routineResult != nil), isCalm: reduceMotion || TestSupport.isCalm)
                .background {
                    let journey = model.data.journey
                    if journey.stage == .dawnCrystal, !journey.hidesCrystal {
                        SkyCrystal(crystal: journey.newest, isUp: going == nil, isRight: model.sky.place < 0.5).transition(.opacity)
                    }
                }
        } bottom: {
            ZStack(alignment: .top) {
                if let going { RunBottom(run: going).transition(.swap(reduceMotion)) }
                else if let run { SummaryBottom(run: run).transition(.swap(reduceMotion)) }
                else { StartBottom().transition(.swap(reduceMotion)) }
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: run?.index) { _, new in new != nil }
        .sensoryFeedback(.impact(weight: .light), trigger: run?.isPaused ?? false)
        // A tap on Done has its own.
        .sensoryFeedback(.impact(weight: .medium), trigger: run?.isResting ?? false) { _, new in new && !(run.map { $0.finished.contains($0.current.id) } ?? false) }
        .sensoryFeedback(.success, trigger: run?.finished.count ?? 0) { old, new in new > old }
    }
}

/// Sky above, ground below, the horizon between them. Scrolls only when the text is too large to fit.
struct MorningPage<Top: View, Line: View, Bottom: View>: View {
    let phase: Sky.Phase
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
                        .background(Palette.ground)
                        // The ground goes on below, so no sky shows under it while the page grows or shrinks.
                        .background(alignment: .bottom) { Palette.ground.frame(height: 1000).offset(y: 999) }
                }
                .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .coversStatusBar()
            .background {
                VStack(spacing: 0) {
                    SkyView(phase: phase)
                    Palette.ground.frame(height: geo.size.height * 0.2)
                }
                .ignoresSafeArea()
            }
        }
        // The keyboard belongs to the editor on top; this page stays as it is behind it.
        .ignoresSafeArea(.keyboard)
    }
}

private struct BigNumber: View {
    let text: String
    var size: CGFloat = 112
    var countsDown = true
    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .light))
            .monospacedDigit()
            .tracking(-3)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundStyle(Palette.ink)
            .contentTransition(.numericText(countsDown: countsDown))
    }
}

// MARK: While it runs

private struct RunTop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmsEnd = false
    let run: RoutineRun

    private var task: RoutineTask { run.current }

    private var caption: String {
        guard let next = run.next else { return "until your routine ends" }
        if run.timeUp != nil { return "Time's up for \(task.name). Next: \(next.name)" }
        return run.isResting || run.cooldown == 0 ? "until \(next.name) starts" : "until your cooldown, then \(next.name)"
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

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                GlassIconButton(title: "End routine", symbol: "xmark") { confirmsEnd = true }
                    .confirmationDialog("End your routine?", isPresented: $confirmsEnd, titleVisibility: .visible) {
                        Button("End routine", role: .destructive) { withAnimation(.smooth(duration: 0.5)) { model.closeRun() } }
                        Button("Keep going", role: .cancel) {}
                    }
                Spacer()
                if !run.isPaused {
                    GlassIconButton(title: "Pause", symbol: "pause.fill") { withAnimation(.smooth) { model.pauseRun() } }.transition(.pop(reduceMotion))
                }
            }
            Spacer(minLength: 8)
            Badge(symbol: symbol, size: 64, scalloped: true, fill: Palette.ground.opacity(0.6), ink: Palette.ink)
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
                    .foregroundStyle(Palette.ink.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(!run.isPaused)
                    .id(text)
                    .transition(.swap(reduceMotion))
            }
            Spacer(minLength: 8)
        }
    }

    static func clock(_ left: TimeInterval) -> String {
        let seconds = Int(left.rounded(.up))
        let end = String(format: "%02d", seconds % 60)
        return seconds < 3600 ? "\(seconds / 60):\(end)" : "\(seconds / 3600):" + String(format: "%02d", seconds / 60 % 60) + ":\(end)"
    }
}

private struct RunBottom: View {
    @Environment(AppModel.self) private var model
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
            ZStack { buttons }
        }
    }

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

private extension RunBottom {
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
                Badge(symbol: finished ? "checkmark" : task.symbol, size: 50, scalloped: finished || now,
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHere = TestSupport.isCalm

    var body: some View {
        let isSet = isHere || reduceMotion
        Badge(symbol: "checkmark", size: 64, scalloped: isSet, fill: Palette.ground.opacity(0.6), ink: Palette.ink)
            .rotationEffect(.degrees(isSet ? 0 : -80))
            .scaleEffect(isSet ? 1 : 0.5)
            .onAppear { withAnimation(.spring(duration: 0.8, bounce: 0.4).delay(0.15)) { isHere = true } }
    }
}

private struct SummaryTop: View {
    let run: RoutineRun

    private var title: LocalizedStringKey {
        run.finished.isEmpty ? "Routine ended" : run.finished.count == run.tasks.count ? "Routine complete" : "Done for today"
    }

    var body: some View {
        VStack(spacing: 4) {
            Spacer(minLength: 24)
            DoneBadge()
            Text(title).font(.title.weight(.semibold)).foregroundStyle(Palette.ink).padding(.top, 8).accessibilityAddTraits(.isHeader)
            BigNumber(text: "\(run.finished.count) of \(run.tasks.count)", size: 84).animation(.snappy(duration: 0.3), value: run.finished.count)
            Text(run.timeUp == nil ? "tasks finished" : "Time's up for \(run.current.name)").foregroundStyle(Palette.ink.opacity(0.8))
            Spacer(minLength: 96)
        }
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
                        Button("Start again") {
                            withAnimation(.smooth(duration: 0.5)) {
                                model.closeRun()
                                model.startRoutine()
                            }
                        }
                        .buttonStyle(MorphButtonStyle(kind: .tonal))
                        .transition(.swap(reduceMotion))
                    } else {
                        ConfirmButton(task: run.current).transition(.swap(reduceMotion))
                    }
                }
                Button("Close") { withAnimation(.smooth(duration: 0.5)) { model.closeRun() } }.buttonStyle(MorphButtonStyle(kind: run.timeUp == nil ? .main : .tonal))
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
        if let result { return result.isComplete ? "Routine complete" : "Done for today" }
        switch model.dayPart {
        case .morning: return "Good morning"
        case .afternoon: return "Good afternoon"
        case .evening: return "Good evening"
        }
    }

    private var summary: String {
        if let result {
            guard result.isComplete else { return "\(result.finished) of \(result.total) tasks finished" }
            let rest = switch model.dayPart {
            case .morning: "Enjoy your morning."
            case .afternoon: "Enjoy your afternoon."
            case .evening: "Enjoy your evening."
            }
            return (result.total == 1 ? "Your task is done. " : "All \(result.total) tasks are done. ") + rest
        }
        let tasks = model.todaysTasks
        guard !tasks.isEmpty else { return "Nothing planned for today" }
        let hasBreaks = tasks.count > 1 && model.data.running.cooldown > 0
        return "\(tasks.count) \(tasks.count == 1 ? "task" : "tasks"), \(model.data.minutes(of: tasks)) min\(hasBreaks ? " with cooldowns" : "")"
    }
}

private struct StartBottom: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    private var isDone: Bool { model.routineResult != nil }
    private func water(in tasks: [RoutineTask]) -> (bottleML: Int, goal: Int)? {
        for task in tasks { if case .water(let bottleML, let goal) = task.kind { return (bottleML, goal) } }
        return nil
    }

    var body: some View {
        let tasks = model.todaysTasks
        VStack(alignment: .leading, spacing: 28) {
            ZStack {
                if tasks.isEmpty {
                    Button("Add a task") { model.sheet = .newTask }.buttonStyle(MorphButtonStyle()).transition(.swap(reduceMotion))
                } else {
                    Button(isDone ? "Start again" : "Start") { withAnimation(.smooth(duration: 0.5)) { model.startRoutine() } }
                        .buttonStyle(MorphButtonStyle(kind: isDone ? .tonal : .main))
                        .accessibilityIdentifier("start")
                        .transition(.swap(reduceMotion))
                }
            }
            if !model.data.morning.reminds || model.openPage == "startTime" {
                card("Set a start time", "Be told when your routine starts") { model.sheet = .startTime }.opensPage("startTime").transition(.settle(reduceMotion))
            } else if model.notificationsBlocked {
                card("Turn on notifications", "They are off, so your start time can't reach you") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                .transition(.settle(reduceMotion))
            }
            if let water = water(in: tasks) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Water").sectionTitle()
                    WaterDrops(bottleML: water.bottleML, goal: water.goal)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Palette.quiet.opacity(0.6), in: .rect(cornerRadius: 26))
                }
                .transition(.settle(reduceMotion))
            }
            if !model.data.tasks(in: model.todaysProfile.id).isEmpty || model.openPage == "routine" { list(of: tasks).transition(.settle(reduceMotion)) }
            if !model.events.isEmpty { EventList().transition(.settle(reduceMotion)) }
            if model.data.suggestsPresets { PresetSuggestions().transition(.settle(reduceMotion)) }
        }
        .padding(.bottom, 8)
    }

    private func card(_ title: String, _ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Badge(symbol: "bell.fill", fill: Tint.orange.fill, ink: Tint.orange.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    Text(text).font(.subheadline).foregroundStyle(Palette.soft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .background(Palette.quiet.opacity(0.6), in: .rect(cornerRadius: 26))
        }
        .buttonStyle(.press)
    }

    private func list(of tasks: [RoutineTask]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Tasks").sectionTitle()
                Spacer()
                Button("Edit") { model.sheet = .routine }.font(.body.weight(.semibold)).frame(minHeight: 44).opensPage("routine", radius: 14).accessibilityIdentifier("editRoutine")
            }
            VStack(spacing: 3) {
                ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                    Button { model.sheet = .editTask(task) } label: {
                        HStack(spacing: 14) {
                            Badge(symbol: task.symbol, fill: task.tint.fill, ink: task.tint.ink)
                            Text(task.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Text("\(task.minutes) min").foregroundStyle(Palette.soft).monospacedDigit()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(Palette.quiet.opacity(0.6), in: TileShape.make(index: index, count: tasks.count))
                    }
                    .buttonStyle(.press)
                    .opensPage(task.id.uuidString, radius: 20)
                    .transition(.settle(reduceMotion))
                }
            }
        }
    }
}

extension RoutineTask {
    var tint: Tint { if case .water = kind { .blue } else { .orange } }
}
