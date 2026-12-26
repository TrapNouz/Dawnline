import SwiftUI
import DawnlineCore

/// The routines of today as stops on a line. A small sun lies on the one that is shown, and glides along when another one is chosen.
/// In Lines there is no sun: the lines themselves part around it.
/// Only there once there are several.
struct RoutineLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Where the light rests, counted in stops. Nil until the page is there.
    @State private var place: Double?
    @State private var glide: LightGlide?
    /// Where a finger holds it.
    @State private var held: LightGlide.Pose?
    /// Counts the stops that it passes under a finger.
    @State private var passed = 0

    static let height: CGFloat = 124, middle: CGFloat = 43, add: CGFloat = 52
    private static let space = "routineLine"

    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }
    private var least: CGFloat { typeSize > .xLarge ? 112 : 86 }

    var body: some View {
        let routines = model.todaysRoutines, chosen = routines.firstIndex { $0.id == model.todaysRoutine.id } ?? 0
        GeometryReader { geo in track(routines, chosen: chosen, room: geo.size.width - Self.add) }
        .frame(height: Self.height)
        .onCard()
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear { arrive(among: routines, at: chosen) }
        .onChange(of: routines.map(\.id)) { old, new in
            // A new stop moves the others along, and the light stays on its own.
            guard let place, let index = new.firstIndex(of: old[min(old.count - 1, max(0, Int(place.rounded())))]) else { return }
            self.place = Double(index)
        }
        .onChange(of: chosen) { _, new in go(to: Double(new)) }
        .task(id: glide?.start) {
            guard glide != nil else { return }
            try? await Task.sleep(for: .seconds(LightGlide.time + 0.05))
            if !Task.isCancelled { glide = nil }
        }
        .sensoryFeedback(.selection, trigger: passed)
        .sensoryFeedback(.selection, trigger: model.todaysRoutine.id)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Routines of today")
        .accessibilityIdentifier("routineLine")
    }

    /// Scrolls sideways once there are too many for the screen.
    private func track(_ routines: [DayRoutine], chosen: Int, room: CGFloat) -> some View {
        let count = CGFloat(routines.count), slot = max(least, room / max(1, count)), fits = slot * count <= room + 0.5
        return ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                line(routines, chosen: chosen, slot: slot, canDrag: fits).frame(width: slot * count + Self.add, height: Self.height)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onChange(of: chosen, initial: true) { old, new in
                guard !fits else { return }
                withAnimation(old == new ? nil : .smooth(duration: LightGlide.way)) { scroll.scrollTo(routines[new].id, anchor: .center) }
            }
        }
    }

    // MARK: The light

    /// After a routine the light is still on that one. A moment later it goes on to the next, if there is one to go to.
    private func arrive(among routines: [DayRoutine], at chosen: Int) {
        guard place == nil else { return }
        let last = model.takeLight()
        place = Double(routines.firstIndex { $0.id == last } ?? chosen)
        guard place != Double(chosen) else { return }
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            go(to: Double(model.todaysRoutines.firstIndex { $0.id == model.todaysRoutine.id } ?? 0))
        }
    }

    private func pose(at now: Date) -> LightGlide.Pose {
        if let held { return held }
        return glide?.pose(at: now) ?? .resting(at: place ?? 0)
    }

    private func go(to new: Double) {
        let from = pose(at: .now).place
        place = new
        held = nil
        guard !isCalm, abs(from - new) > 0.01 else { return glide = nil }
        // The tasks of the other routine come at the same moment, and that can take a frame or two. The light sets off once they are there, or it would jump ahead.
        let waiting = LightGlide(from: from, to: new, start: .distantFuture)
        glide = waiting
        Task { if glide == waiting { glide = LightGlide(from: from, to: new, start: .now) } }
    }

    /// It follows the finger, from the sun itself, so that the page still scrolls everywhere else.
    private func drag(slot: CGFloat, count: Int) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let new = min(Double(count) - 1, max(0, Double(value.location.x / slot) - 0.5)), old = pose(at: .now)
                if Int(new.rounded()) != Int(old.place.rounded()) { passed += 1 }
                glide = nil
                let phase = -Date.now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000) * 13
                held = .held(at: new, side: abs(new - old.place) < 0.002 ? old.side : new > old.place ? 1 : -1, phase: phase)
            }
            .onEnded { _ in
                let routines = model.todaysRoutines, index = min(routines.count - 1, max(0, Int(pose(at: .now).place.rounded())))
                go(to: Double(index))
                model.show(routines[index].id)
            }
    }

    // MARK: What there is to see

    private func line(_ routines: [DayRoutine], chosen: Int, slot: CGFloat, canDrag: Bool) -> some View {
        TimelineView(.animation(paused: glide == nil && held == nil)) { time in
            let pose = pose(at: time.date), isInk = Appearance.shared.isInk
            ZStack(alignment: .topLeading) {
                Drawing(pose: pose, slot: slot, count: routines.count, isInk: isInk)
                light(isInk: isInk).position(x: x(pose.place, slot), y: Self.middle)
                HStack(spacing: 0) {
                    ForEach(Array(routines.enumerated()), id: \.element.id) { index, routine in
                        stop(routine, light: max(0, 1 - abs(pose.place - Double(index)) * 1.7), isChosen: index == chosen)
                            .frame(width: slot, height: Self.height)
                            .id(routine.id)
                            .transition(.pop(reduceMotion))
                    }
                    addButton
                }
                if canDrag {
                    // Over the chosen stop: taps go on to it, and a pull takes the sun along.
                    Circle().fill(.clear).frame(width: 64, height: 64).contentShape(.circle)
                        .onTapGesture { edit(routines[chosen]) }
                        .gesture(drag(slot: slot, count: routines.count))
                        .position(x: x(Double(chosen), slot), y: Self.middle)
                        .accessibilityHidden(true)
                }
            }
            .coordinateSpace(.named(Self.space))
        }
    }

    private func x(_ place: Double, _ slot: CGFloat) -> CGFloat { slot * CGFloat(place + 0.5) }

    @ViewBuilder private func light(isInk: Bool) -> some View {
        if isInk { Circle().fill(Palette.tick).frame(width: 48, height: 48).allowsHitTesting(false).accessibilityHidden(true) } else { LittleSun() }
    }

    /// `light` is how much of the light is on it, 0 to 1.
    private func stop(_ routine: DayRoutine, light: Double, isChosen: Bool) -> some View {
        let isLit = light > 0.5, detail = model.detail(of: routine)
        return Button { if isChosen { edit(routine) } else { model.show(routine.id) } } label: {
            VStack(spacing: 2) {
                icon(routine, light: light).padding(.top, Self.middle - 26)
                Text(routine.name).font(.subheadline.weight(isLit ? .semibold : .medium)).foregroundStyle(isLit ? Palette.ink : Palette.soft).padding(.top, 3)
                Text(detail).font(.caption).foregroundStyle(Palette.soft).contentTransition(.opacity)
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.95))
        .background(alignment: .top) { Color.clear.frame(width: 52, height: 52).opensPage("routine \(routine.id.uuidString)", radius: 26).padding(.top, Self.middle - 26) }
        .accessibilityLabel(routine.name)
        .accessibilityValue(detail)
        .accessibilityHint(isChosen ? "Opens it to change it" : "Shows its tasks")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("routine \(routine.name)")
    }

    private func icon(_ routine: DayRoutine, light: Double) -> some View {
        let isInk = Appearance.shared.isInk, symbol = Image(systemName: InkSymbol.now(routine.symbol))
        return ZStack {
            symbol.font(.system(size: 17, weight: isInk ? .light : .medium)).foregroundStyle(Palette.soft).opacity(1 - min(1, light * 2))
            symbol.font(.system(size: 20, weight: isInk ? .regular : .semibold)).foregroundStyle(isInk ? Palette.onTick : LittleSun.ink).opacity(max(0, light * 2 - 1))
        }
        .frame(width: 52, height: 52)
        .overlay(alignment: .bottomTrailing) {
            if model.isDone(routine) {
                Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Palette.onTick).frame(width: 18, height: 18)
                    .background(Palette.tick, in: .circle)
                    .overlay { Circle().stroke(isInk ? Palette.page : .clear, lineWidth: 1.5) }
                    .transition(.pop(reduceMotion))
            }
        }
    }

    private func edit(_ routine: DayRoutine) { model.sheet = .editRoutine(routine) }

    private var addButton: some View {
        Button { model.sheet = .newRoutine } label: {
            Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.soft).frame(width: 44, height: 44).contentShape(.circle)
        }
        .buttonStyle(.press(0.9))
        .opensPage("newRoutine", radius: 22)
        .padding(.top, Self.middle - 22)
        .frame(width: Self.add, height: Self.height, alignment: .top)
        .accessibilityLabel("Add a routine")
        .accessibilityIdentifier("addRoutine")
    }
}

/// The line and the places of the stops on it.
private struct Drawing: View {
    let pose: LightGlide.Pose
    let slot: CGFloat
    let count: Int
    let isInk: Bool

    var body: some View {
        Canvas { context, size in
            let light = Double(slot) * (pose.place + 0.5), middle = Double(RoutineLine.middle), end = Double(size.width - RoutineLine.add)
            if isInk { lines(context, light: light, middle: middle, end: end) } else { path(context, light: light, middle: middle, end: end) }
            // The stops stand on their own ground, whatever colour the card has.
            var holes = context
            holes.blendMode = .clear
            for index in 0..<count { holes.fill(circle(index, middle, isInk ? 24 : 20), with: .color(.black)) }
            for index in 0..<count { context.fill(circle(index, middle, 20), with: .color(isInk ? Palette.quiet : Palette.ink.opacity(0.08))) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func circle(_ index: Int, _ middle: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: Double(slot) * (Double(index) + 0.5) - radius, y: middle - radius, width: 2 * radius, height: 2 * radius))
    }

    /// From one place to another, with the wave of the light on it.
    private func stretch(from start: Double, to end: Double, light: Double, at height: Double) -> Path {
        var path = Path()
        for (index, x) in stride(from: start, through: max(start, end), by: 2).enumerated() {
            let point = CGPoint(x: x, y: height + 5 * pose.ripple(behind: (light - x) * pose.side))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    /// The day so far in the colour of the sun, the rest is still quiet.
    private func path(_ context: GraphicsContext, light: Double, middle: Double, end: Double) {
        let style = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
        var rest = Path()
        rest.move(to: CGPoint(x: light, y: middle))
        rest.addLine(to: CGPoint(x: end, y: middle))
        context.stroke(rest, with: .color(Palette.ink.opacity(0.1)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        // On the way back the light takes its colour along, and what it leaves behind fades.
        if pose.side < 0, pose.wave > 0 {
            let far = min(end, light + 170), colours = Gradient(colors: [Palette.line.opacity(pose.wave), Palette.line.opacity(0)])
            context.stroke(stretch(from: light, to: far, light: light, at: middle), with: .linearGradient(colours, startPoint: CGPoint(x: light, y: 0), endPoint: CGPoint(x: far, y: 0)), style: style)
        }
        let colours = Gradient(colors: [Palette.line.opacity(0.2), Palette.line])
        context.stroke(stretch(from: 0, to: light, light: light, at: middle), with: .linearGradient(colours, startPoint: .zero, endPoint: CGPoint(x: max(1, light), y: 0)), style: style)
    }

    private func lines(_ context: GraphicsContext, light: Double, middle: Double, end: Double) {
        let colours = Gradient(stops: [.init(color: Palette.tick, location: 0), .init(color: Palette.tick, location: 0.82), .init(color: Palette.tick.opacity(0), location: 1)])
        for number in 0..<8 {
            let off = (Double(number) - 3.5) * 5.2, side = off < 0 ? -1.0 : 1.0
            var path = Path()
            for x in stride(from: -2, through: end + 2, by: 2) {
                let near = (x - light) / 33, room = max(0, 30 - abs(off) * 0.55) * exp(-near * near)
                let point = CGPoint(x: x, y: middle + off + side * room + 5 * pose.ripple(behind: (light - x) * pose.side))
                if x < 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            var faint = context
            faint.opacity = 0.62 - 0.09 * abs(Double(number) - 3.5)
            faint.stroke(path, with: .linearGradient(colours, startPoint: .zero, endPoint: CGPoint(x: end, y: 0)), lineWidth: 1.1)
        }
    }
}

/// The sun of the hill, as small as an icon.
struct LittleSun: View {
    /// Dark enough to be read on it, day and night.
    static let ink = Color(uiColor: UIColor(hex: 0x6A3204))
    private static let disc = [0xFFFDF6, 0xFFE9B8, 0xFFCF7D].map { Color(uiColor: UIColor(hex: $0)) }
    private static let glow = Color(uiColor: UIColor(hex: 0xFFB861))

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Self.glow.opacity(0.55), Self.glow.opacity(0.16), Self.glow.opacity(0)], center: .center, startRadius: 14, endRadius: 62)).frame(width: 124, height: 124)
            Circle().fill(RadialGradient(colors: Self.disc, center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: 30)).frame(width: 52, height: 52)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
