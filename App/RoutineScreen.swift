import SwiftUI
import DawnlineCore

struct RoutineScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let run = model.run {
            if run.isOver { SummaryScreen(run: run) } else { RunScreen(run: run) }
        } else {
            StartScreen()
        }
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

private struct RunScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmsEnd = false
    let run: RoutineRun

    private var calm: Bool { reduceMotion || TestSupport.isOn }
    private var task: RoutineTask { run.current }

    private var caption: String {
        guard let next = run.next else { return "until your routine ends" }
        return run.isResting ? "free time until \(next.name) starts" : "until \(next.name) starts"
    }

    private var pausedCaption: String {
        let left = Self.clock(run.remaining(at: .now))
        return run.isResting ? "\(left) of free time left" : "\(left) left for \(task.name)"
    }

    var body: some View {
        MorningPage(phase: model.sky.phase) {
            VStack(spacing: 0) {
                HStack {
                    GlassIconButton(title: "End routine", symbol: "xmark") { confirmsEnd = true }
                        .confirmationDialog("End your routine?", isPresented: $confirmsEnd, titleVisibility: .visible) {
                            Button("End routine", role: .destructive) { withAnimation { model.closeRun() } }
                            Button("Keep going", role: .cancel) {}
                        }
                    Spacer()
                    if !run.isPaused {
                        GlassIconButton(title: "Pause", symbol: "pause.fill") { withAnimation(.smooth) { model.pauseRun() } }
                    }
                }
                Spacer(minLength: 8)
                Badge(symbol: run.isPaused ? "pause.fill" : run.isResting ? "checkmark" : task.symbol, size: 64, scalloped: true, fill: Palette.ground.opacity(0.6), ink: Palette.ink)
                Text(run.isPaused ? "Paused" : task.name)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .padding(.top, 10)
                    .accessibilityAddTraits(.isHeader)
                TimelineView(.periodic(from: run.pausedAt ?? run.startedAt, by: 1)) { context in
                    // Counts up while paused, and down otherwise.
                    let shown = run.isPaused ? run.pauseLength(at: context.date).rounded(.down) : run.remaining(at: context.date).rounded(.up)
                    BigNumber(text: Self.clock(shown), countsDown: !run.isPaused)
                        .animation(calm ? nil : .snappy(duration: 0.3), value: Int(shown))
                        .accessibilityLabel(Text("\(Duration.seconds(shown).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))) \(run.isPaused ? "paused" : caption)"))
                        .accessibilityAddTraits(.updatesFrequently)
                        .accessibilityIdentifier("timer")
                }
                Text(run.isPaused ? pausedCaption : caption)
                    .font(.body)
                    .foregroundStyle(Palette.ink.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(!run.isPaused)
                Spacer(minLength: 8)
            }
        } line: {
            TimelineView(.animation(minimumInterval: calm ? 1 : 1.0 / 30, paused: run.isPaused)) { context in
                HorizonView(progress: run.progress(at: context.date),
                            phase: calm ? 0 : (context.date.timeIntervalSinceReferenceDate * 1.4).truncatingRemainder(dividingBy: 2 * .pi),
                            moonAge: model.sky.hasMoon ? model.sky.moonAge : nil)
            }
        } bottom: {
            VStack(spacing: 24) {
                if case .water(let bottleML, let goal) = task.kind {
                    WaterDrops(bottleML: bottleML, goal: goal)
                } else {
                    TaskDots(run: run)
                }
                buttons
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: run.index)
        .sensoryFeedback(.impact(weight: .light), trigger: run.isPaused)
        .sensoryFeedback(.success, trigger: run.finished.count)
    }

    @ViewBuilder private var buttons: some View {
        if run.isPaused {
            Button { withAnimation(.smooth) { model.resumeRun() } } label: { Label("Resume", systemImage: "play.fill") }
                .buttonStyle(MorphButtonStyle())
                .accessibilityIdentifier("resume")
        } else if run.isResting {
            Button { withAnimation(.smooth) { model.startNext(after: task.id) } } label: { Text("Start \(run.next?.name ?? "") now") }
                .buttonStyle(MorphButtonStyle())
                .accessibilityIdentifier("startNext")
        } else {
            HStack(spacing: 8) {
                Button("+1 min") { withAnimation(.smooth) { model.addMinute(to: task.id) } }
                    .buttonStyle(MorphButtonStyle(kind: .tonal))
                    .accessibilityLabel("Add 1 minute")
                    .frame(maxWidth: 104)
                Button("Done") { withAnimation(.smooth) { model.finish(task.id) } }
                    .buttonStyle(MorphButtonStyle())
                    .accessibilityIdentifier("done")
                Button("Skip") { withAnimation(.smooth) { model.startNext(after: task.id) } }
                    .buttonStyle(MorphButtonStyle(kind: .tonal))
                    .frame(maxWidth: 104)
            }
        }
    }

    static func clock(_ left: TimeInterval) -> String {
        let seconds = Int(left.rounded(.up))
        let end = String(format: "%02d", seconds % 60)
        return seconds < 3600 ? "\(seconds / 60):\(end)" : "\(seconds / 3600):" + String(format: "%02d", seconds / 60 % 60) + ":\(end)"
    }
}

/// The tasks around the current one: finished, now, and still to come.
private struct TaskDots: View {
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
            }
        }
        .animation(.smooth, value: window)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Task \(run.index + 1) of \(run.tasks.count), \(run.finished.count) done")
    }
}

// MARK: When it is over

private struct SummaryScreen: View {
    @Environment(AppModel.self) private var model
    let run: RoutineRun

    private var title: LocalizedStringKey {
        run.finished.isEmpty ? "Routine ended" : run.finished.count == run.tasks.count ? "Routine complete" : "Done for today"
    }

    var body: some View {
        MorningPage(phase: model.sky.phase) {
            VStack(spacing: 4) {
                Spacer(minLength: 24)
                Badge(symbol: "checkmark", size: 64, scalloped: true, fill: Palette.ground.opacity(0.6), ink: Palette.ink)
                Text(title).font(.title.weight(.semibold)).foregroundStyle(Palette.ink).padding(.top, 8).accessibilityAddTraits(.isHeader)
                BigNumber(text: "\(run.finished.count) of \(run.tasks.count)", size: 84)
                Text("tasks finished").foregroundStyle(Palette.ink.opacity(0.8))
                Spacer(minLength: 96)
            }
        } line: {
            HorizonView(sky: model.sky, isFull: true)
        } bottom: {
            VStack(spacing: 24) {
                TaskDots(run: run)
                HStack(spacing: 8) {
                    Button("Start again") {
                        withAnimation(.smooth) {
                            model.closeRun()
                            model.startRoutine()
                        }
                    }
                    .buttonStyle(MorphButtonStyle(kind: .tonal))
                    Button("Close") { withAnimation(.smooth) { model.closeRun() } }.buttonStyle(MorphButtonStyle())
                }
            }
        }
    }
}

// MARK: Before it starts

private struct StartScreen: View {
    @Environment(AppModel.self) private var model

    private var tasks: [RoutineTask] { model.todaysTasks }
    private var water: (bottleML: Int, goal: Int)? {
        for task in tasks { if case .water(let bottleML, let goal) = task.kind { return (bottleML, goal) } }
        return nil
    }

    var body: some View {
        MorningPage(phase: model.sky.phase) {
            VStack(spacing: 6) {
                HStack {
                    if model.data.usesProfiles { ProfileMenu() }
                    Spacer()
                    GlassIconButton(title: "Settings", symbol: "gearshape.fill") { model.sheet = .settings }
                }
                Spacer(minLength: 40)
                if result != nil {
                    Badge(symbol: "checkmark", size: 64, scalloped: true, fill: Palette.ground.opacity(0.6), ink: Palette.ink).padding(.bottom, 4)
                }
                Text(title)
                    .multilineTextAlignment(.center)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(summary).font(.title3).foregroundStyle(Palette.ink.opacity(0.8)).multilineTextAlignment(.center)
                Spacer(minLength: 96)
            }
        } line: {
            HorizonView(sky: model.sky, isFull: result != nil)
        } bottom: {
            VStack(alignment: .leading, spacing: 28) {
                if tasks.isEmpty {
                    Button("Add a task") { model.sheet = .newTask }.buttonStyle(MorphButtonStyle())
                } else {
                    Button(result == nil ? "Start" : "Start again") { withAnimation(.smooth) { model.startRoutine() } }
                        .buttonStyle(MorphButtonStyle(kind: result == nil ? .main : .tonal))
                        .accessibilityIdentifier("start")
                }
                if !model.data.morning.reminds { setUpCard }
                if let water {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Water").sectionTitle()
                        WaterDrops(bottleML: water.bottleML, goal: water.goal)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Palette.quiet.opacity(0.6), in: .rect(cornerRadius: 26))
                    }
                }
                if !model.data.tasks(in: model.todaysProfile.id).isEmpty { taskList }
                if !model.events.isEmpty { EventList() }
                if model.data.suggestsPresets { PresetSuggestions() }
            }
            .padding(.bottom, 8)
        }
    }

    private var result: RoutineResult? { model.routineResult }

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
        guard !tasks.isEmpty else { return "Nothing planned for today" }
        let minutes = tasks.reduce(0) { $0 + $1.minutes }
        return "\(tasks.count) \(tasks.count == 1 ? "task" : "tasks"), \(minutes) min"
    }

    private var setUpCard: some View {
        Button { model.sheet = .settings } label: {
            HStack(spacing: 14) {
                Badge(symbol: "bell.fill", fill: Tint.orange.fill, ink: Tint.orange.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Set a start time").font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    Text("Be told when your routine starts").font(.subheadline).foregroundStyle(Palette.soft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .background(Palette.quiet.opacity(0.6), in: .rect(cornerRadius: 26))
        }
        .buttonStyle(.plain)
    }

    private var taskList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Tasks").sectionTitle()
                Spacer()
                Button("Edit") { model.sheet = .routine }.font(.body.weight(.semibold)).frame(minHeight: 44).accessibilityIdentifier("editRoutine")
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
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

extension RoutineTask {
    var tint: Tint { if case .water = kind { .blue } else { .orange } }
}
