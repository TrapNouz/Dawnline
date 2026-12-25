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
    @State private var clock = DawnClock()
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
                    if isCalm { motion = DawnMotion(run: new) } else { motion.follow(new, isDone: isDone, in: frame, at: clock.start(at: .now)) }
                }
            }
        }
        .task(id: motion.movedAt) {
            guard let moved = motion.movedAt, await clock.waits(until: moved + DawnMotion.length) else { return }
            motion.rest()
            clock.rest()
        }
        .task(id: motion.landsAt) {
            guard let lands = motion.landsAt, await clock.waits(until: lands) else { return }
            landings += 1
        }
        // It can be felt when the sun lands.
        .sensoryFeedback(.success, trigger: landings)
    }

    private func page(_ run: RoutineRun, _ frame: DawnFrame) -> some View {
        let isMoving = motion.movedAt != nil, isStill = run.isPaused && !isMoving
        // While nothing much happens, only the stars need a new picture now and then.
        let pace = isCalm ? 1 : isMoving ? nil : ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.25 : 1.0 / 15
        return ZStack(alignment: .topLeading) {
            // Nothing on the page below can be tapped through it.
            Color.black.opacity(0.001).ignoresSafeArea()
            TimelineView(.animation(minimumInterval: pace, paused: isStill)) { time in
                // While nothing moves, the timeline stands still and its date is an old one.
                picture(run, frame, at: isStill ? .now : isMoving && !isCalm ? clock.picture(at: time.date) : time.date)
            }
            .inside(frame)
        }
        // On its way out, the page below can be used already.
        .allowsHitTesting(!motion.isLeaving)
        .accessibilityHidden(motion.isLeaving)
    }

    /// Everything as it is at one moment. The sky and the land lie behind, the words are there once for each side, and the sun flies over all of it.
    private func picture(_ run: RoutineRun, _ frame: DawnFrame, at now: Date) -> some View {
        let pose = motion.pose(at: now, in: frame, badge: model.badgeSpot, isStill: isCalm), cut = pose.top - frame.above
        // The sun belongs to the day.
        let sun = isEvening ? nil : pose.sun.map { Spot($0.spot.x, $0.spot.y - frame.above) }, there = min(pose.here, pose.words)
        let marks = RunMarks(run: run, line: run.dawnLine(least: frame.least), frame: frame, flights: pose.flights.map(RunMarks.Tick.init))
        return ZStack(alignment: .topLeading) {
            DawnScene(top: pose.top, here: pose.here, sun: pose.sun?.spot, up: pose.sun?.up ?? 0, glow: pose.glow, flash: pose.flash, promise: pose.promise, isEvening: isEvening, isSoft: scheme == .dark)
                .environment(\.colorScheme, ahead)
                .fills(frame)
            DawnStars(top: pose.top, isBelow: isEvening, seconds: seconds(now)).fills(frame).shows(isEvening ? pose.here : 1)
            ZStack(alignment: .topLeading) {
                // White on the glow right above the line needs a little help.
                RunWords(run: run, place: .ahead).equatable().shadow(color: .black.opacity(isEvening ? 0 : 0.4), radius: 5)
                marks
            }
            .environment(\.colorScheme, ahead)
            .inside(frame)
            .mask { DawnCut(top: cut, isBelow: false).still() }
            .shows(pose.words)
            ZStack(alignment: .topLeading) {
                RunWords(run: run, place: .done).equatable()
                marks
            }
            .environment(\.colorScheme, done)
            .inside(frame)
            .mask { DawnCut(top: cut, isBelow: true, sun: sun).still() }
            .shows(there)
            .accessibilityHidden(true)
            // These are for tapping, so there is only one of each.
            RunWords(run: run, place: nil) { waterY = $0 }.equatable().environment(\.colorScheme, pose.top < waterY ? done : ahead).inside(frame).shows(there)
            RunButtons(run: run).padding(.horizontal, 20).padding(.bottom, 20).environment(\.colorScheme, done).inside(frame, .bottom).shows(there)
            DawnFlights(top: pose.top, rays: pose.rays, flights: pose.flights).fills(frame).allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func seconds(_ now: Date) -> Double { isCalm ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000) }
}

private extension View {
    /// Fills the screen, behind the clock and the tab bar too.
    func fills(_ frame: DawnFrame) -> some View { self.frame(width: CGFloat(frame.width), height: CGFloat(frame.height)).offset(y: CGFloat(-frame.above)).still() }
    /// From the clock to the tab bar. The pictures are higher than that, and would stretch everything beside them.
    func inside(_ frame: DawnFrame, _ alignment: Alignment = .topLeading) -> some View {
        self.frame(width: CGFloat(frame.width), height: CGFloat(frame.height - frame.above - frame.below), alignment: alignment)
    }
    /// What changes with every picture must not be animated on top of that.
    func still() -> some View { transaction { $0.animation = nil } }
    func shows(_ part: Double) -> some View { animation(nil) { $0.opacity(part) } }
}

private extension DawnClock {
    /// Until it is that late on this clock, which can fall behind. False when something else came first.
    @MainActor func waits(until date: Date) async -> Bool {
        while !Task.isCancelled {
            let left = date.timeIntervalSince(time(.now))
            guard left > 0 else { return true }
            try? await Task.sleep(for: .seconds(left))
        }
        return false
    }
}

extension DawnFrame {
    init(_ geo: GeometryProxy) {
        let above = Double(geo.safeAreaInsets.top), below = Double(geo.safeAreaInsets.bottom)
        self.init(width: Double(geo.size.width), height: Double(geo.size.height) + above + below, above: above, below: below)
    }
}

/// The words in the middle of the page. They are there once in the colours of the night and once in those of the day, at exactly the same place.
private struct RunWords: View, Equatable {
    let run: RoutineRun
    /// Nil keeps the room for them, and shows only the drops of a water task.
    let place: RunTitle.Place?
    /// Tells where the drops are, from the top of the screen.
    var dropsAt: (Double) -> Void = { _ in }

    /// Pictures come many times a second, and the words change once in that time at most.
    nonisolated static func == (one: Self, other: Self) -> Bool { one.run == other.run && one.place == other.place }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 62)
            Spacer(minLength: 8)
            // The marks at the side need their room.
            ZStack { if let place { RunTitle(run: run, place: place) } else { RunTitle(run: run).hidden() } }.padding(.horizontal, 58)
            if case .water(let bottleML, let goal) = run.current.kind {
                let drops = WaterDrops(bottleML: bottleML, goal: goal)
                ZStack {
                    if place == nil { drops.onGeometryChange(for: Double.self) { Double($0.frame(in: .global).midY) } action: { dropsAt($0) } } else { drops.hidden() }
                }
                .padding(.top, 14)
            }
            Spacer(minLength: 8)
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

/// The sky ahead with the light coming up behind the line, the land that is done, and the line itself.
/// All of it is one picture, so that the line can never be a step away from the land.
struct DawnScene: View {
    let top: Double
    /// How much of the land is there.
    let here: Double
    let sun: Spot?
    let up: Double
    let glow: Double
    let flash: Double
    let promise: Double
    let isEvening: Bool
    let isSoft: Bool

    var body: some View {
        Canvas { context, size in
            let width = Double(size.width), height = Double(size.height), arc = DawnArc(width: width)
            var sky = context
            sky.clip(to: arc.side(top: top, isBelow: false, height: height))
            paintSky(&sky, size, arc)
            if here > 0 {
                let stops = isEvening ? DawnColors.dusk : isSoft ? DawnColors.softDay : DawnColors.day, start = top - 4
                var land = context
                land.opacity = here
                land.fill(arc.side(top: top, isBelow: true, height: height), with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: 0, y: start), endPoint: CGPoint(x: 0, y: start + (isEvening ? 420 : 300))))
            }
            if top > -70, top < height + 40 { context.paintLine(arc, top: top, sun: sun?.x ?? 0, up: up, flash: flash) }
        }
        .accessibilityHidden(true)
    }

    private func paintSky(_ sky: inout GraphicsContext, _ size: CGSize, _ arc: DawnArc) {
        let all = Path(CGRect(x: 0, y: min(0, top) - 80, width: size.width + 6, height: size.height + 160)), end = CGPoint(x: 0, y: size.height)
        if isEvening {
            let colours = Sky.Phase.dusk.colors
            sky.fill(all, with: .linearGradient(Gradient(stops: [.init(color: colours[0], location: 0), .init(color: colours[1], location: 0.45), .init(color: colours[2], location: 0.84)]), startPoint: .zero, endPoint: end))
        } else {
            sky.fill(all, with: .linearGradient(Gradient(stops: DawnColors.night), startPoint: .zero, endPoint: end))
            // In the dark, light adds to what is there.
            sky.blendMode = .plusLighter
        }
        let middle = CGPoint(x: arc.width / 2, y: top + arc.radius)
        sky.fill(all, with: .radialGradient(Gradient(stops: DawnColors.air(isEvening ? glow * 0.8 : glow)), center: middle, startRadius: arc.radius - 2, endRadius: arc.radius + 230))
        if promise > 0 { sky.paintGlow(0xFFC27A, at: Spot(34, arc.y(at: 34, top: top)), radius: 60 + 130 * promise, opacity: 0.6 * promise) }
        guard let sun else { return }
        sky.paintGlow(0xFFD9A0, at: sun, radius: 170 + 60 * glow, opacity: 0.8 * min(1, max(0, up)))
        sky.blendMode = .normal
        sky.paintSun(at: sun, radius: SunLeap.size)
    }
}

/// The stars, in a picture of their own because they are the only thing that moves all the time.
struct DawnStars: View {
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

/// The rays of a new sun, and the suns that jump. They fly in front of everything.
private struct DawnFlights: View {
    let top: Double
    let rays: [Mark]
    let flights: [DawnMotion.Flight]

    var body: some View {
        Canvas { context, size in
            if !rays.isEmpty {
                var sky = context
                sky.clip(to: DawnArc(width: Double(size.width)).side(top: top, isBelow: false, height: Double(size.height)))
                sky.paint(rays)
            }
            for flight in flights {
                context.paint(flight.marks)
                if let ball = flight.ball { context.paintSun(at: ball.spot, radius: ball.radius) }
            }
        }
    }
}

/// Night, day and the line between them, for a page that sends the line from place to place.
struct GlidingDawn: View {
    let place: DawnGlide.Place
    let isSoft: Bool
    let isCalm: Bool
    @State private var glide: DawnGlide
    @State private var clock = DawnClock()
    @State private var isMoving = false

    init(place: DawnGlide.Place, isSoft: Bool, isCalm: Bool) {
        self.place = place
        self.isSoft = isSoft
        self.isCalm = isCalm
        _glide = State(initialValue: DawnGlide(to: place))
    }

    var body: some View {
        GeometryReader { geo in
            let arc = DawnArc(width: Double(geo.size.width))
            TimelineView(.animation(paused: !isMoving)) { time in
                let now = glide.place(at: isMoving ? clock.picture(at: time.date) : .distantFuture), x = 34 + now.sun * (arc.width - 68)
                ZStack {
                    DawnScene(top: now.top, here: 1, sun: Spot(x, arc.y(at: x, top: now.top) - 5), up: 1, glow: 0.78, flash: 0, promise: 0, isEvening: false, isSoft: isSoft)
                    DawnStars(top: now.top, isBelow: false, seconds: 0)
                }
            }
        }
        .onChange(of: place) { _, new in
            guard !isCalm else { return glide = DawnGlide(to: new) }
            let now = clock.start(at: .now)
            glide = DawnGlide(from: glide.place(at: now), to: new, since: now)
            isMoving = true
        }
        .task(id: glide) {
            guard isMoving, await clock.waits(until: glide.endsAt) else { return }
            isMoving = false
            clock.rest()
        }
        .accessibilityHidden(true)
    }
}
