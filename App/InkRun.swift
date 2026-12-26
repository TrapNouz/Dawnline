import SwiftUI
import DawnlineCore

/// A running routine in the theme of the lines. The time of a task rises from the bottom as many fine lines that move like water.
/// Done fills the screen in one go, and the cooldown drains it again.
struct InkRunPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nil before it starts and once it is over.
    let run: RoutineRun?
    let isDone: Bool
    @State private var motion: InkMotion

    init(run: RoutineRun?, isDone: Bool) {
        self.run = run
        self.isDone = isDone
        _motion = State(initialValue: InkMotion(run: run))
    }

    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }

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

    private func quiet(_ frame: DawnFrame) -> some View {
        func stop(_ y: Double, _ part: Double) -> Gradient.Stop { .init(color: .black.opacity(part), location: min(1, max(0, y / max(1, frame.height)))) }
        return LinearGradient(stops: [stop(0, 0.16), stop(frame.above, 0.16), stop(frame.above + 14, 0.42), stop(frame.above + 52, 0.42), stop(frame.above + 96, 1),
                                      stop(frame.height - frame.below - 8, 1), stop(frame.height - frame.below + 8, 0.34), stop(frame.height, 0.34)], startPoint: .top, endPoint: .bottom)
    }

    private func picture(_ run: RoutineRun, _ pose: InkMotion.Pose, _ frame: DawnFrame) -> some View {
        ZStack(alignment: .topLeading) {
            Palette.page.fillsPage(frame).opacity(pose.here)
            // Behind the clock, the small buttons and the tabs they are fainter, or a line would cross them out.
            InkLines(surface: pose.surface).fillsPage(frame).mask(alignment: .topLeading) { quiet(frame).fillsPage(frame) }.opacity(pose.here)
            ZStack(alignment: .top) {
                InkWords(run: run).equatable().animation(nil) { $0.opacity(pose.words) }
                if let task = motion.finished { InkFinished(task: task, seconds: run.ran[task.id], tick: pose.tick).animation(nil) { $0.opacity(pose.name) } }
                InkControls(run: run).equatable().animation(nil) { $0.opacity(motion.isLeaving ? pose.here : pose.fall == nil ? 1 : pose.words) }
            }
            .frame(width: CGFloat(frame.width), height: CGFloat(frame.height - frame.above - frame.below))
            .opacity(pose.here)
            if let fall = pose.fall, let start = model.startFrame { InkLine(from: start, fall: fall).fill(Palette.tick).fillsPage(frame) }
        }
        .transaction { $0.animation = nil }
    }
}

private extension View {
    /// All of the screen, behind the clock and the tab bar too.
    func fillsPage(_ frame: DawnFrame) -> some View { self.frame(width: CGFloat(frame.width), height: CGFloat(frame.height)).offset(y: CGFloat(-frame.above)) }
}

/// The time that has passed, as lines. The page behind them stays as dark as it is.
struct InkLines: View {
    let surface: InkSurface

    var body: some View {
        Canvas { context, size in context.paintLines(surface, on: size, colour: Palette.tick) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension GraphicsContext {
    /// `every` leaves some out, for a picture so small that they would run together.
    func paintLines(_ surface: InkSurface, on size: CGSize, colour: Color, every: Int = 1, width: Double = 1.15) {
        let wide = Double(size.width), high = Double(size.height), step = max(1, wide / 88)
        for number in stride(from: 0, to: InkSurface.lines, by: every) {
            // The deeper ones are below the screen while there is only a little of it.
            guard surface.line(number, at: wide / 2, width: wide, height: high) < high + 80 * wide / 440 else { continue }
            var path = Path()
            for x in stride(from: -step, through: wide + step, by: step) {
                let point = CGPoint(x: x, y: surface.line(number, at: x, width: wide, height: high))
                if x < 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            stroke(path, with: .color(colour.opacity(InkSurface.strength(of: number))), lineWidth: number == 0 ? width * 2.4 : width)
        }
    }
}

private extension View {
    /// Behind words the lines step back softly, so that everything can be read.
    func onQuietLines() -> some View { background {
        // A gradient, because a blur would be worked out anew with every second.
        EllipticalGradient(stops: [.init(color: Palette.page.opacity(0.94), location: 0), .init(color: Palette.page.opacity(0.88), location: 0.45), .init(color: Palette.page.opacity(0), location: 1)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .padding(.horizontal, -50).padding(.vertical, -64).allowsHitTesting(false).accessibilityHidden(true)
    } }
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
            RunTitle(run: run, place: .ahead).padding(.horizontal, 20).onQuietLines()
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
            .onQuietLines()
            Spacer(minLength: 8)
            Color.clear.frame(height: 128)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// The buttons at the top and at the bottom.
private struct InkControls: View, Equatable {
    let run: RoutineRun

    var body: some View {
        VStack(spacing: 0) {
            RunTopBar(run: run)
                .overlay { InkPlace(run: run) }
                .padding(.horizontal, 20).padding(.top, 8)
            Spacer(minLength: 0)
            RunButtons(run: run).padding(.horizontal, 20).padding(.bottom, 20)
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

/// The same as `DrawingWarmUp`, for the lines: each kind of drawing is done once behind the first page, so that Start doesn't have to wait for it.
struct LinesWarmUp: View {
    private static var isDone = false
    @State private var isOn = false

    var body: some View {
        ZStack {
            if isOn {
                ZStack {
                    InkLines(surface: InkSurface(level: 0.7, swell: 6, seconds: 1)).mask { LinearGradient(colors: [.black.opacity(0.3), .black], startPoint: .top, endPoint: .bottom) }
                    VStack {
                        BigNumber(text: "0:59").contentTransition(.numericText())
                        Badge(symbol: "bed.double.fill", size: 64)
                        InkTick().trim(from: 0, to: 0.7).stroke(Palette.ink, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)).frame(width: 112, height: 84)
                        Button("Done") {}.buttonStyle(MorphButtonStyle())
                    }
                    .onQuietLines()
                }
                .frame(width: 330, height: 420)
                .overlay { Palette.page }
            }
        }
        .task {
            guard !Self.isDone, (try? await Task.sleep(for: .seconds(0.5))) != nil else { return }
            Self.isDone = true
            isOn = true
            try? await Task.sleep(for: .seconds(1))
            isOn = false
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
