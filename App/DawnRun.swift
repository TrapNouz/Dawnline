import SwiftUI
import DawnlineCore

/// A routine that is running. What lies ahead is night, what is behind is day, and the line between them climbs with the time.
/// In the evening it is the other way round: the light goes out, until it is time to sleep.
///
/// It lies over the page it was started from. Night falls on that page, and lets it go again at the end.
struct DawnRunPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nil before it starts and once it is over.
    let run: RoutineRun?
    /// The last task was done, so its sun has somewhere to go.
    let isDone: Bool
    let isEvening: Bool
    /// What is on the page, and everything that moves on it.
    @State private var motion: DawnMotion
    /// Counts the suns that have landed.
    @State private var landings = 0
    /// Where the drops of a water task are, from the top of the screen.
    @State private var waterY = 0.0

    init(run: RoutineRun?, isDone: Bool, isEvening: Bool) {
        self.run = run
        self.isDone = isDone
        self.isEvening = isEvening
        _motion = State(initialValue: DawnMotion(run: run))
    }

    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }
    private var ahead: ColorScheme { isEvening ? scheme : .dark }
    private var done: ColorScheme { isEvening ? .dark : .light }

    var body: some View {
        GeometryReader { geo in
            let frame = DawnFrame(geo)
            ZStack(alignment: .topLeading) {
                if let shown = motion.run { page(shown, frame).transition(isCalm ? .opacity : .identity) }
                if let shown = motion.run, !motion.isLeaving {
                    RunTopBar(run: shown).padding(.horizontal, 20).padding(.top, 8).environment(\.colorScheme, ahead).transition(.opacity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .onChange(of: run) { _, new in
                // The words and the buttons change softly. The light has a pace of its own.
                withAnimation(.smooth(duration: 0.4)) {
                    if isCalm { motion = DawnMotion(run: new) } else { motion.follow(new, isDone: isDone, in: frame, at: .now) }
                }
            }
        }
        .task(id: motion.movedAt) {
            guard motion.movedAt != nil else { return }
            try? await Task.sleep(for: .seconds(DawnMotion.length))
            if !Task.isCancelled { motion.rest() }
        }
        .task(id: motion.landsAt) {
            guard let lands = motion.landsAt else { return }
            try? await Task.sleep(for: .seconds(max(0, lands.timeIntervalSinceNow)))
            if !Task.isCancelled { landings += 1 }
        }
        // It can be felt when the sun lands.
        .sensoryFeedback(.success, trigger: landings)
    }

    private func page(_ run: RoutineRun, _ frame: DawnFrame) -> some View {
        let line = run.dawnLine(least: frame.least), isMoving = motion.movedAt != nil, isStill = run.isPaused && !isMoving
        let aheadWords = RunWords(run: run, part: .ahead), doneWords = RunWords(run: run, part: .done), water = RunWords(run: run, part: .water) { waterY = $0 }
        return ZStack(alignment: .topLeading) {
            // Nothing on the page below can be tapped through it.
            Color.black.opacity(0.001).ignoresSafeArea()
            // While nothing much happens, only the stars need a new picture now and then.
            let pace = isCalm ? 1 : isMoving ? nil : ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.25 : 1.0 / 15
            TimelineView(.animation(minimumInterval: pace, paused: isStill)) { time in
                // While nothing moves, the timeline stands still and its date is an old one.
                let now = isStill ? .now : time.date, pose = motion.pose(at: now, in: frame, badge: model.badgeSpot, isStill: isCalm)
                let cut = pose.top - frame.above, sun = pose.sun.map { Spot($0.spot.x, $0.spot.y - frame.above) }
                // On whichever side is night.
                let stars = DawnStars(top: pose.top, isBelow: isEvening, seconds: seconds(now)).fills(frame)
                let marks = RunMarks(run: run, line: line, frame: frame, flights: pose.flights.map(RunMarks.Tick.init))
                ZStack(alignment: .topLeading) {
                    DawnSky(top: pose.top, sun: pose.sun?.spot, up: pose.sun?.up ?? 0, glow: pose.glow, promise: pose.promise, isEvening: isEvening).environment(\.colorScheme, ahead).fills(frame)
                    if !isEvening { stars }
                    ZStack(alignment: .topLeading) {
                        aheadWords
                        marks
                    }
                    .environment(\.colorScheme, ahead)
                    .mask { DawnCut(top: cut, isBelow: false).still() }
                    .shows(pose.words)
                    ZStack(alignment: .topLeading) {
                        DawnLand(top: pose.top, isEvening: isEvening, isSoft: scheme == .dark).fills(frame)
                        if isEvening { stars }
                        ZStack(alignment: .topLeading) {
                            doneWords
                            marks
                        }
                        .environment(\.colorScheme, done)
                        .mask { DawnCut(top: cut, isBelow: true, sun: isEvening ? nil : sun).still() }
                        .shows(pose.words)
                    }
                    .shows(pose.here)
                    .accessibilityHidden(true)
                    DawnRim(top: pose.top, sun: pose.sun?.spot.x ?? 0, up: pose.sun?.up ?? 0, flash: pose.flash, rays: pose.rays, flights: pose.flights).fills(frame).allowsHitTesting(false).accessibilityHidden(true)
                    water.environment(\.colorScheme, pose.top < waterY ? done : ahead).shows(min(pose.here, pose.words))
                    VStack {
                        Spacer()
                        RunButtons(run: run).padding(.horizontal, 20).padding(.bottom, 20)
                    }
                    .environment(\.colorScheme, done)
                    .shows(min(pose.here, pose.words))
                }
            }
            .frame(width: CGFloat(frame.width), height: CGFloat(frame.height - frame.above - frame.below), alignment: .topLeading)
        }
        // On its way out, the page below can be used already.
        .allowsHitTesting(!motion.isLeaving)
        .accessibilityHidden(motion.isLeaving)
    }

    private func seconds(_ now: Date) -> Double { isCalm ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000) }
}

private extension View {
    /// Fills the screen, behind the clock and the tab bar too.
    func fills(_ frame: DawnFrame) -> some View { self.frame(width: CGFloat(frame.width), height: CGFloat(frame.height)).offset(y: CGFloat(-frame.above)).still() }
    /// What changes with every picture must not be animated on top of that.
    func still() -> some View { transaction { $0.animation = nil } }
    func shows(_ part: Double) -> some View { animation(nil) { $0.opacity(part) } }
}

extension DawnFrame {
    init(_ geo: GeometryProxy) {
        let above = Double(geo.safeAreaInsets.top), below = Double(geo.safeAreaInsets.bottom)
        self.init(width: Double(geo.size.width), height: Double(geo.size.height) + above + below, above: above, below: below)
    }
}

/// The words in the middle of the page. They are there once in the colours of the night and once in those of the day, at exactly the same place.
private struct RunWords: View {
    enum Part { case ahead, done, water }
    let run: RoutineRun
    let part: Part
    /// Tells where the drops are, from the top of the screen.
    var place: (Double) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 62)
            Spacer(minLength: 8)
            ZStack {
                let title = RunTitle(run: run, place: part == .done ? .done : .ahead)
                if part == .water { title.hidden() } else { title }
            }
            // The marks at the side need their room.
            .padding(.horizontal, 58)
            if case .water(let bottleML, let goal) = run.current.kind {
                ZStack {
                    let drops = WaterDrops(bottleML: bottleML, goal: goal)
                    // These are for tapping, so there is only one of them.
                    if part == .water { drops.onGeometryChange(for: Double.self) { Double($0.frame(in: .global).midY) } action: { place($0) } } else { drops.hidden() }
                }
                .padding(.top, 14)
            }
            Spacer(minLength: 8)
            Spacer(minLength: 0)
            Color.clear.frame(height: 128)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A mark for each task, at the height the light has when it is over. The ones that were done are ticked.
private struct RunMarks: View {
    /// A tick that a sun is on its way to.
    struct Tick: Equatable {
        let task: UUID?
        let size: Double
        let hasLanded: Bool

        init(_ flight: DawnMotion.Flight) {
            task = flight.task
            size = flight.tick
            hasLanded = flight.hasLanded
        }
    }

    let run: RoutineRun
    let line: DawnLine
    let frame: DawnFrame
    let flights: [Tick]

    var body: some View {
        let way = frame.low - frame.high, room = zip(line.marks, [0] + line.marks).map { ($0 - $1) * way }.min() ?? 38, size = CGFloat(min(34, max(8, room - 4)))
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(run.tasks.enumerated()), id: \.element.id) { index, task in
                let flight = flights.last { $0.task == task.id }
                mark(task, index, size, isWaiting: flight?.hasLanded == false)
                    .frame(width: size, height: size)
                    .animation(nil) { $0.scaleEffect(flight?.size ?? 1) }
                    .position(x: CGFloat(frame.markX), y: CGFloat(frame.markY(line.marks[index]) - frame.above))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Task \(run.index + 1) of \(run.tasks.count), \(run.finished.count) done")
    }

    /// `isWaiting` means its sun is still in the air.
    @ViewBuilder private func mark(_ task: RoutineTask, _ index: Int, _ size: CGFloat, isWaiting: Bool) -> some View {
        if run.finished.contains(task.id), !isWaiting {
            Circle().fill(Palette.tick).padding(size * 0.09).overlay { Image(systemName: "checkmark").font(.system(size: size * 0.34, weight: .bold)).foregroundStyle(.white) }
        } else if isWaiting || index == run.index && !run.isResting {
            Circle().fill(Palette.ink).overlay { symbol(task, size, Palette.onInk) }
        } else if index <= run.index {
            // Left without being done.
            Circle().fill(Palette.ink.opacity(0.07)).overlay { symbol(task, size, Palette.quietInk) }
        } else {
            Circle().strokeBorder(Palette.ink.opacity(0.34), lineWidth: 1.4).overlay { symbol(task, size, Palette.ink.opacity(0.66)) }
        }
    }

    /// Very small marks are only dots.
    @ViewBuilder private func symbol(_ task: RoutineTask, _ size: CGFloat, _ colour: Color) -> some View {
        if size >= 20 { Image(systemName: task.symbol).font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(colour) }
    }
}

// MARK: Pictures

/// The side that lies ahead: a night sky, or an evening one, with the light coming up behind the line.
private struct DawnSky: View {
    let top: Double
    let sun: Spot?
    let up: Double
    let glow: Double
    let promise: Double
    let isEvening: Bool

    var body: some View {
        Canvas { context, size in
            let width = Double(size.width), height = Double(size.height), arc = DawnArc(width: width), sky = arc.side(top: top, isBelow: false, height: height)
            let end = CGPoint(x: 0, y: size.height)
            context.clip(to: sky)
            if isEvening {
                let colours = Sky.Phase.dusk.colors
                context.fill(sky, with: .linearGradient(Gradient(stops: [.init(color: colours[0], location: 0), .init(color: colours[1], location: 0.45), .init(color: colours[2], location: 0.84)]), startPoint: .zero, endPoint: end))
            } else {
                context.fill(sky, with: .linearGradient(Gradient(stops: DawnColors.night), startPoint: .zero, endPoint: end))
                // In the dark, light adds to what is there.
                context.blendMode = .plusLighter
            }
            let middle = CGPoint(x: width / 2, y: top + arc.radius)
            context.fill(sky, with: .radialGradient(Gradient(stops: DawnColors.air(isEvening ? glow * 0.8 : glow)), center: middle, startRadius: arc.radius - 2, endRadius: arc.radius + 230))
            if promise > 0 { context.paintGlow(0xFFC27A, at: Spot(34, arc.y(at: 34, top: top)), radius: 60 + 130 * promise, opacity: 0.6 * promise) }
            if let sun {
                context.paintGlow(0xFFD9A0, at: sun, radius: 170 + 60 * glow, opacity: 0.8 * min(1, max(0, up)))
                context.blendMode = .normal
                context.paintSun(at: sun, radius: SunLeap.size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The stars, in a picture of their own because they are the only thing that moves all the time.
private struct DawnStars: View {
    let top: Double
    /// In the evening the night lies below the line.
    let isBelow: Bool
    let seconds: Double

    var body: some View {
        Canvas { context, size in
            let arc = DawnArc(width: Double(size.width))
            context.paintStars(on: size, seconds: seconds) { x, y in
                let away = isBelow ? y - arc.y(at: x, top: top) - 30 : arc.y(at: x, top: top) - y - 24
                return min(1, max(0, away / 160))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The side that is done: the land in the morning light, or in the dark.
private struct DawnLand: View {
    let top: Double
    let isEvening: Bool
    let isSoft: Bool

    var body: some View {
        Canvas { context, size in
            let land = DawnArc(width: Double(size.width)).side(top: top, isBelow: true, height: Double(size.height))
            let stops = isEvening ? DawnColors.dusk : isSoft ? DawnColors.softDay : DawnColors.day, start = top - 4
            context.fill(land, with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: 0, y: start), endPoint: CGPoint(x: 0, y: start + (isEvening ? 420 : 300))))
        }
    }
}

/// The line itself, and whatever the sun does on top of everything else.
private struct DawnRim: View {
    let top: Double
    let sun: Double
    let up: Double
    let flash: Double
    let rays: [Mark]
    let flights: [DawnMotion.Flight]

    var body: some View {
        Canvas { context, size in
            let width = Double(size.width), height = Double(size.height), arc = DawnArc(width: width)
            if top > -70, top < height + 40 { context.paintLine(arc.path(top: top), width: width, sun: sun, up: up, flash: flash) }
            if !rays.isEmpty {
                var sky = context
                sky.clip(to: arc.side(top: top, isBelow: false, height: height))
                sky.paint(rays)
            }
            for flight in flights {
                context.paint(flight.marks)
                if let ball = flight.ball { context.paintSun(at: ball.spot, radius: ball.radius) }
            }
        }
    }
}
