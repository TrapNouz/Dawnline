import SwiftUI
import DawnlineCore

/// A running routine in Ink. The time of a task rises from the bottom like ink, and every word turns over right where the edge crosses it.
/// Done fills the screen in one go, and the cooldown drains it again.
struct InkRunPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nil before it starts and once it is over.
    let run: RoutineRun?
    let isDone: Bool
    @State private var motion: InkMotion
    /// Whether the buttons at the top and those at the bottom lie in the ink.
    @State private var isTopWet = false
    @State private var isBottomWet = false

    init(run: RoutineRun?, isDone: Bool) {
        self.run = run
        self.isDone = isDone
        _motion = State(initialValue: InkMotion(run: run))
    }

    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }
    /// The colours above the ink, and those in it.
    private var wet: ColorScheme { scheme == .dark ? .light : .dark }

    var body: some View {
        GeometryReader { geo in
            let frame = DawnFrame(geo)
            ZStack(alignment: .topLeading) { if let shown = motion.run { page(shown, frame).transition(isCalm ? .opacity : .identity) } }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .onChange(of: run) { _, new in
                    // The words change softly. The ink has a pace of its own.
                    withAnimation(.smooth(duration: 0.4)) { if isCalm { motion = InkMotion(run: new) } else { motion.follow(new, isDone: isDone, at: .now) } }
                }
        }
        .task(id: motion.movedAt) {
            guard let moved = motion.movedAt else { return }
            let end = motion.leavesAt ?? moved.addingTimeInterval(InkMotion.length)
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            if !Task.isCancelled { motion.rest() }
        }
        .onDisappear { model.isBarWet = false }
    }

    private func page(_ run: RoutineRun, _ frame: DawnFrame) -> some View {
        let isMoving = motion.movedAt != nil, isStill = run.isPaused && !isMoving
        // The calm waves are slow. Only what happens needs every picture.
        let pace = isCalm ? 1 : isMoving ? nil : ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.2 : 1.0 / 30
        return ZStack(alignment: .topLeading) {
            // Nothing on the page below can be tapped through it.
            Color.black.opacity(0.001).ignoresSafeArea()
            TimelineView(.animation(minimumInterval: pace, paused: isStill)) { time in
                // While nothing moves, the timeline stands still and its date is an old one.
                picture(run, motion.pose(at: isStill ? .now : time.date, isStill: isCalm), frame)
            }
        }
        .allowsHitTesting(!motion.isLeaving)
        .accessibilityHidden(motion.isLeaving)
    }

    private func picture(_ run: RoutineRun, _ pose: InkMotion.Pose, _ frame: DawnFrame) -> some View {
        // Full means full up to the clock of the iPhone. That stays readable, like a glass that is full to the brim.
        let brim = frame.above + 2, middle = pose.surface.y(at: frame.width / 2, width: frame.width, height: frame.height, brim: brim)
        return ZStack(alignment: .topLeading) {
            Palette.page.fillsPage(frame).opacity(pose.here)
            InkShape(surface: pose.surface, brim: brim).fill(Palette.page).environment(\.colorScheme, wet).fillsPage(frame).opacity(pose.here)
            side(run, pose, frame, brim, isWet: false)
            side(run, pose, frame, brim, isWet: true)
            if let fall = pose.fall, let start = model.startFrame { InkLine(from: start, fall: fall).fill(Palette.ink).fillsPage(frame) }
        }
        .transaction { $0.animation = nil }
        .onChange(of: middle < frame.above + 40, initial: true) { _, now in isTopWet = now }
        .onChange(of: middle < frame.height - frame.below - 52, initial: true) { _, now in isBottomWet = now }
        .onChange(of: middle < frame.height - 62 && pose.here > 0.5, initial: true) { _, now in withAnimation(.smooth(duration: 0.3)) { model.isBarWet = now } }
    }

    /// Everything on the page once: above the ink, or in it.
    private func side(_ run: RoutineRun, _ pose: InkMotion.Pose, _ frame: DawnFrame, _ brim: Double, isWet: Bool) -> some View {
        ZStack(alignment: .top) {
            InkWords(run: run).equatable().animation(nil) { $0.opacity(pose.words) }
            if let task = motion.finished { InkFinished(task: task, seconds: run.ran[task.id], tick: pose.tick).animation(nil) { $0.opacity(pose.name) } }
            InkControls(run: run, takesTop: isWet == isTopWet, takesBottom: isWet == isBottomWet).equatable().animation(nil) { $0.opacity(motion.isLeaving ? pose.here : pose.fall == nil ? 1 : pose.words) }
        }
        .frame(width: CGFloat(frame.width), height: CGFloat(frame.height - frame.above - frame.below))
        .environment(\.colorScheme, isWet ? wet : scheme)
        .mask(alignment: .topLeading) { InkShape(surface: pose.surface, brim: brim, isAbove: !isWet).fillsPage(frame) }
        .opacity(pose.here)
    }
}

private extension View {
    /// All of the screen, behind the clock and the tab bar too.
    func fillsPage(_ frame: DawnFrame) -> some View { self.frame(width: CGFloat(frame.width), height: CGFloat(frame.height)).offset(y: CGFloat(-frame.above)) }
}

/// The ink, or what is above it.
struct InkShape: Shape {
    let surface: InkSurface
    var brim: Double?
    var isAbove = false

    func path(in rect: CGRect) -> Path {
        let width = Double(rect.width), height = Double(rect.height), end = isAbove ? -40 : height + 40
        return Path { path in
            path.move(to: CGPoint(x: 0, y: end))
            for x in stride(from: 0, through: width, by: 3) { path.addLine(to: CGPoint(x: x, y: surface.y(at: x, width: width, height: height, brim: brim))) }
            path.addLine(to: CGPoint(x: width, y: surface.y(at: width, width: width, height: height, brim: brim)))
            path.addLine(to: CGPoint(x: width, y: end))
            path.closeSubpath()
        }
    }
}

/// The button that starts it turns into a line, and that falls to the bottom.
private struct InkLine: Shape {
    let from: CGRect
    let fall: InkMotion.Pose.Fall

    func path(in rect: CGRect) -> Path {
        let flat = CGFloat(fall.flat), height = from.height + (3 - from.height) * flat, wide = from.width + (rect.width + 8 - from.width) * flat
        let middle = from.midY + (rect.maxY - from.midY) * CGFloat(fall.drop)
        let box = CGRect(x: from.midX + (rect.midX - from.midX) * flat - wide / 2, y: middle - height / 2, width: wide, height: height)
        return Path(roundedRect: box, cornerRadius: height / 2)
    }
}

/// What is running and how much of its time is left, in the middle of the page.
private struct InkWords: View, Equatable {
    let run: RoutineRun

    /// Pictures come many times a second, and the words change once in that time at most.
    nonisolated static func == (one: Self, other: Self) -> Bool { one.run == other.run }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 62)
            Spacer(minLength: 8)
            RunTitle(run: run, place: .ahead).padding(.horizontal, 20)
            if case .water(let bottleML, let goal) = run.current.kind { WaterDrops(bottleML: bottleML, goal: goal).padding(.top, 14) }
            Spacer(minLength: 8)
            Color.clear.frame(height: 128)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The task that was just done. A pen draws its tick where the time was.
private struct InkFinished: View {
    let task: RoutineTask
    /// How long it took.
    let seconds: TimeInterval?
    let tick: Double

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 62)
            Spacer(minLength: 8)
            VStack(spacing: 0) {
                Badge(symbol: task.symbol, size: 64)
                Text(task.name).font(.title.weight(.semibold)).foregroundStyle(Palette.ink).multilineTextAlignment(.center).padding(.top, 10)
                BigNumber(text: "0:00").hidden().overlay {
                    InkTick().trim(from: 0, to: tick).stroke(Palette.ink, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)).frame(width: 112, height: 84)
                }
                Text(seconds.map { "in \(RunSettings.text(max(1, Int($0.rounded()))))" } ?? "Done").font(.body).foregroundStyle(Palette.soft)
            }
            .padding(.horizontal, 20)
            Spacer(minLength: 8)
            Color.clear.frame(height: 128)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// The buttons at the top and at the bottom. They are there twice, and the taps go to those that can be seen.
private struct InkControls: View, Equatable {
    let run: RoutineRun
    let takesTop: Bool
    let takesBottom: Bool

    var body: some View {
        VStack(spacing: 0) {
            RunTopBar(run: run)
                .overlay { InkPlace(run: run) }
                .padding(.horizontal, 20).padding(.top, 8).allowsHitTesting(takesTop).accessibilityHidden(!takesTop)
            Spacer(minLength: 0)
            RunButtons(run: run).padding(.horizontal, 20).padding(.bottom, 20).allowsHitTesting(takesBottom).accessibilityHidden(!takesBottom)
        }
    }
}

/// "2 of 6", unless Dawnline is listening: that is more important then.
private struct InkPlace: View {
    @Environment(AppModel.self) private var model
    let run: RoutineRun

    var body: some View {
        if model.heard == nil {
            Text("\(run.index + 1) of \(run.tasks.count)").font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Palette.soft)
                .contentTransition(.numericText())
                .accessibilityLabel("Task \(run.index + 1) of \(run.tasks.count), \(run.finished.count) done")
        }
    }
}

/// The top of the start page in Ink: what comes, and one very large number.
struct InkStartTop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: LocalizedStringKey
    /// For a day that is done, or one without tasks.
    let summary: String

    var body: some View {
        let tasks = model.todaysTasks, minutes = model.data.minutes(of: tasks), result = model.routineResult
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(model.today.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.subheadline.weight(.medium)).foregroundStyle(Palette.soft)
                Spacer(minLength: 8)
                if model.data.usesProfiles { ProfileMenu().transition(.pop(reduceMotion)) }
                GlassIconButton(title: "Settings", symbol: "gearshape.fill") { model.sheet = .settings }.opensPage("settings", radius: 23).padding(.trailing, -11)
            }
            Text(title).font(.system(size: typeSize.isAccessibilitySize ? 52 : 42, weight: .semibold)).tracking(-1.2).foregroundStyle(Palette.ink).contentTransition(.opacity).accessibilityAddTraits(.isHeader)
            if let result {
                InkTick().stroke(Palette.ink, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)).frame(width: 104, height: 78).padding(.vertical, 40).padding(.leading, 4)
                    .accessibilityHidden(true)
                Text(summary).font(.body.weight(.medium)).foregroundStyle(Palette.soft).id(result.isComplete)
            } else if !tasks.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    BigNumber(text: "\(minutes)", size: 168)
                    Text("min").font(.title2.weight(.medium)).foregroundStyle(Palette.soft)
                }
                .padding(.leading, -7)
                .animation(.snappy(duration: 0.4), value: minutes)
                .accessibilityElement(children: .combine)
                // The clock of the app moves on every minute, and this with it.
                Text("\(tasks.count) \(tasks.count == 1 ? "task" : "tasks"), done at \(model.minute.addingTimeInterval(Double(minutes) * 60).formatted(date: .omitted, time: .shortened))")
                    .font(.body.weight(.medium)).foregroundStyle(Palette.soft).contentTransition(.numericText())
            } else {
                Text(summary).font(.title3).foregroundStyle(Palette.soft).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 20)
    }
}
