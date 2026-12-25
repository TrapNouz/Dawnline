import SwiftUI
import DawnlineCore

// MARK: Colours

enum Palette {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    static let ink = dynamic(0x1C1C1E, 0xF5F5F7)
    static let onInk = dynamic(0xFFFFFF, 0x1C1C1E)
    static let soft = dynamic(0x55555B, 0xB4B4BC)
    static let ground = dynamic(0xFFFFFF, 0x121214)
    static let page = dynamic(0xF2F2F7, 0x0B0B0D)
    static let tile = dynamic(0xFFFFFF, 0x1D1D20)
    static let quiet = dynamic(0xF0F0F4, 0x2A2A2E)
    /// A card on the ground, which is as light as the tiles are elsewhere.
    static let card = dynamic(0xF6F6F8, 0x202024)
    static let sheet = dynamic(0xFFFFFF, 0x2A2A2E)
    /// Between two rows on one card.
    static let hairline = ink.opacity(0.09)
    static let quietInk = dynamic(0x6E6E75, 0xA2A2AA)
    static let tone = dynamic(0xFFE3CB, 0x54321A)
    static let toneInk = dynamic(0x5A2700, 0xFFDCC0)
    static let add = dynamic(0xFFB273, 0xFFA45C)
    static let addInk = dynamic(0x3D1A00, 0x3D1A00)
    static let line = dynamic(0xFF9238, 0xFF9A45)
    static let tick = dynamic(0xD9660F, 0xE8782A)
    /// For what cannot be taken back.
    static let danger = dynamic(0xC4281C, 0xFF968C)
    static let water = dynamic(0x1677E8, 0x4C9BFF)
    static let waterEmpty = dynamic(0xD5D8E0, 0x3A3D45)
    static let skyTop = dynamic(0xCFE2FB, 0x1A2A40)
    static let dawnTop = dynamic(0xFFE6CC, 0x3A2616)

    /// A card takes on a little of what it lies on.
    static func card(_ color: Color, on ground: CardGround) -> Color {
        guard ground != .page, let shade = [tile, quiet, sheet].firstIndex(of: color) else { return color }
        return ground == .night ? nightCards[shade] : lampCards[shade]
    }
    private static let nightCards = [0x1A2040, 0x272E54, 0x2C345C].map { Color(uiColor: UIColor(hex: $0)) }
    private static let lampCards = [0x4B3733, 0x5B4540, 0x674F48].map { Color(uiColor: UIColor(hex: $0)) }
}

/// What cards lie on.
enum CardGround {
    /// A page like any other.
    case page
    /// The night sky of the to-do page, or the lamplight below it.
    case night, lamp
}

extension EnvironmentValues {
    @Entry var cardGround = CardGround.page
    /// What a to-do lies in once it is ticked.
    @Entry var land = DawnGround.day
    /// Joins a row to itself while it goes from the night to the day.
    @Entry var rowSpace: Namespace.ID?
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Tint {
    var fill: Color {
        switch self {
        case .orange: Palette.dynamic(0xFFE3CB, 0x54321A)
        case .blue: Palette.dynamic(0xDCEBFF, 0x1B3557)
        case .green: Palette.dynamic(0xDCF3E2, 0x1C4028)
        case .pink: Palette.dynamic(0xFFE0EA, 0x55233A)
        case .violet: Palette.dynamic(0xEAE3FF, 0x382C5E)
        case .gray: Palette.dynamic(0xE9E9EE, 0x36363B)
        }
    }

    var ink: Color {
        switch self {
        case .orange: Palette.dynamic(0xA34500, 0xFFBE8A)
        case .blue: Palette.dynamic(0x1259AD, 0x9CC8FF)
        case .green: Palette.dynamic(0x1A7539, 0x93DDAA)
        case .pink: Palette.dynamic(0xA81F55, 0xFFA9C6)
        case .violet: Palette.dynamic(0x5B3BB8, 0xC9B8FF)
        case .gray: Palette.dynamic(0x55555B, 0xC6C6CE)
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .orange: "Orange"
        case .blue: "Blue"
        case .green: "Green"
        case .pink: "Pink"
        case .violet: "Violet"
        case .gray: "Gray"
        }
    }
}

// MARK: Shapes

/// A circle that can ripple into the soft scalloped badge. `amount` is 0 for a circle and 1 for the full scallop.
struct ScallopShape: Shape {
    var amount: Double
    var animatableData: Double {
        get { amount }
        set { amount = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = Double(min(rect.width, rect.height)) / 2 / 1.055
        return Path { path in
            for step in 0..<120 {
                let angle = Double(step) / 120 * 2 * Double.pi
                let r = radius * (1 + 0.055 * amount * cos(9 * angle))
                let point = CGPoint(x: Double(rect.midX) + r * sin(angle), y: Double(rect.midY) - r * cos(angle))
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }
}

/// The gentle curve of the horizon, shared by the ground, the line and the sun.
struct Horizon {
    static let top: Double = 40
    let width: Double

    /// `lift` moves the point away from the ground, for the ripple.
    func y(at x: Double, lift: Double = 0) -> Double {
        let radius = max(1, width) * 4 / 3
        let dx = x - width / 2
        return Self.top + radius - ((radius + lift) * (radius + lift) - dx * dx).squareRoot()
    }

    func sunX(progress: Double) -> Double { 30 + progress * (width - 60) }
}

struct GroundShape: Shape {
    func path(in rect: CGRect) -> Path {
        let width = Double(rect.width)
        let horizon = Horizon(width: width)
        return Path { path in
            path.move(to: CGPoint(x: 0, y: rect.maxY))
            for x in stride(from: 0, to: width, by: 4) { path.addLine(to: CGPoint(x: x, y: horizon.y(at: x))) }
            path.addLine(to: CGPoint(x: width, y: horizon.y(at: width)))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// The time that has passed, drawn as a ripple along the horizon that calms down where it meets the sun.
struct RippleLine: Shape {
    var end: Double
    var phase: Double
    /// The line follows the sun when that moves by itself.
    var animatableData: Double {
        get { end }
        set { end = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let horizon = Horizon(width: Double(rect.width))
        return Path { path in
            for x in stride(from: 0, through: max(0, end), by: 2) {
                let calm = min(1, (end - x) / 40)
                let point = CGPoint(x: x, y: horizon.y(at: x, lift: 4 * calm * sin(x / 5.5 - phase)))
                if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}

// MARK: Sky and sun

struct SkyView: View {
    let phase: Sky.Phase

    var body: some View {
        ZStack {
            ForEach(Sky.Phase.allCases, id: \.self) { each in
                LinearGradient(stops: [
                    .init(color: each.colors[0], location: 0),
                    .init(color: each.colors[1], location: 0.45),
                    .init(color: each.colors[2], location: 0.84)
                ], startPoint: .top, endPoint: .bottom)
                .opacity(each == phase ? 1 : 0)
            }
            Stars().opacity(phase == .night ? 1 : 0)
        }
        // Whatever fades out must not let the page behind it through.
        .background(phase.colors[1])
        .animation(.easeInOut(duration: 1.6), value: phase)
        .accessibilityHidden(true)
    }
}

extension Sky.Phase {
    /// Light enough for dark text by day and by night. In dark mode it is the other way round.
    var colors: [Color] {
        switch self {
        case .night: Self.night
        case .dawn: Self.dawn
        case .morning: Self.morning
        case .day: Self.day
        case .dusk: Self.dusk
        }
    }

    private static let night = [Palette.dynamic(0x8E9FD8, 0x070B1C), Palette.dynamic(0xB0BBE4, 0x121B3B), Palette.dynamic(0xD6D8EF, 0x2A3660)]
    private static let dawn = [Palette.dynamic(0xA9BBE6, 0x182345), Palette.dynamic(0xD9CBE0, 0x43375C), Palette.dynamic(0xFFD9B5, 0x8A573F)]
    private static let morning = [Palette.dynamic(0xA5CBF7, 0x17335A), Palette.dynamic(0xDBE6F7, 0x3A5275), Palette.dynamic(0xFFECCF, 0x86694C)]
    private static let day = [Palette.dynamic(0x8EC5FF, 0x123B68), Palette.dynamic(0xCDE5FF, 0x2C5985), Palette.dynamic(0xF6FAFF, 0x5F7F9E)]
    private static let dusk = [Palette.dynamic(0xA3A6DE, 0x171B40), Palette.dynamic(0xE3BBD0, 0x51305A), Palette.dynamic(0xFFC59E, 0x94503A)]
}

/// Always the same stars, so they stay put between two looks at the page.
private struct Stars: View {
    private static let all: [(x: Double, y: Double, size: Double, light: Double)] = {
        var seed: UInt64 = 20_261_223
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 40) / Double(1 << 24)
        }
        return (0..<46).map { _ in (next(), next() * 0.5, 1 + next() * 1.6, 0.35 + next() * 0.55) }
    }()

    var body: some View {
        Canvas { context, size in
            for star in Self.all {
                let spot = CGRect(x: star.x * size.width, y: star.y * size.height, width: star.size, height: star.size)
                context.fill(Path(ellipseIn: spot), with: .color(.white.opacity(star.light)))
            }
        }
    }
}

struct HorizonView: View {
    /// How far the sun or the moon is on its way across, 0 to 1.
    var progress: Double
    /// How high it is above halfway behind the horizon, in points.
    var lift = 0.0
    /// At 1 the line runs all the way, once the routine is done.
    var full = 0.0
    /// 0 is the sun, 1 the moon.
    var moon = 0.0
    var moonAge = 0.5
    var isMoonMirrored = false
    var phase = 0.0

    var body: some View {
        GeometryReader { geo in
            let width = Double(geo.size.width)
            let horizon = Horizon(width: width)
            let x = horizon.sunX(progress: progress)
            ZStack(alignment: .topLeading) {
                ZStack {
                    if moon < 1 { sun.opacity(1 - moon) }
                    if moon > 0 { MoonView(age: moonAge).scaleEffect(x: isMoonMirrored ? -1 : 1).opacity(moon) }
                }
                .position(x: x, y: horizon.y(at: x) - lift)
                GroundShape().fill(Palette.ground)
                RippleLine(end: x + (width - x) * full, phase: phase)
                    .stroke(Palette.line, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(height: 92)
        .accessibilityHidden(true)
    }

    private static let glow: [Gradient.Stop] = [
        .init(color: Palette.dynamic(0xFFF7E4, 0xFFF7E4).opacity(0.95), location: 0),
        .init(color: Palette.dynamic(0xFFE2B0, 0xFFE2B0).opacity(0.6), location: 0.28),
        .init(color: Palette.dynamic(0xFFD7A0, 0xFFD7A0).opacity(0.2), location: 0.62),
        .init(color: Palette.dynamic(0xFFD7A0, 0xFFD7A0).opacity(0), location: 1)
    ]
    private static let disc = [Palette.dynamic(0xFFFDF6, 0xFFFDF6), Palette.dynamic(0xFFE9B8, 0xFFE9B8), Palette.dynamic(0xFFCF7D, 0xFFCF7D)]

    private var sun: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(stops: Self.glow, center: .center, startRadius: 0, endRadius: 210))
                .frame(width: 420, height: 420)
            Circle()
                .fill(RadialGradient(colors: Self.disc, center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: 46))
                .frame(width: 76, height: 76)
        }
    }
}

/// The horizon of the routine page. The sun never jumps: it glides to the start of each task, and back to its place in the sky at the end.
struct RoutineHorizon: View {
    /// Nil before and after the routine.
    let run: RoutineRun?
    let sky: Sky
    let isFull: Bool
    /// Nothing moves by itself.
    let isCalm: Bool
    @State private var shown: Moment
    @State private var glide: Glide?

    private struct Moment: Equatable {
        var run: RoutineRun?
        var sky: Sky
        var isFull: Bool
    }

    private struct Pose: Equatable {
        var progress: Double, lift: Double, full: Double, moon: Double

        func mixed(with other: Pose, by part: Double) -> Pose {
            func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * part }
            return Pose(progress: mix(progress, other.progress), lift: mix(lift, other.lift), full: mix(full, other.full), moon: mix(moon, other.moon))
        }

        func isFar(from other: Pose) -> Bool {
            abs(progress - other.progress) > 0.002 || abs(lift - other.lift) > 0.5 || abs(full - other.full) > 0.002 || moon != other.moon
        }
    }

    private struct Glide {
        static let time = 1.1
        let from: Pose
        let start: Date
    }

    init(run: RoutineRun?, sky: Sky, isFull: Bool, isCalm: Bool) {
        self.run = run
        self.sky = sky
        self.isFull = isFull
        self.isCalm = isCalm
        _shown = State(initialValue: Moment(run: run, sky: sky, isFull: isFull))
    }

    var body: some View {
        let isRunning = shown.run.map { !$0.isPaused } ?? false
        TimelineView(.animation(minimumInterval: isCalm ? 1 : glide == nil ? 1.0 / 30 : nil, paused: !isRunning && glide == nil)) { context in
            // While nothing moves, the timeline stands still and its date is an old one.
            let pose = pose(shown, at: glide == nil && !isRunning ? .now : context.date)
            HorizonView(progress: pose.progress, lift: pose.lift, full: pose.full, moon: pose.moon, moonAge: shown.sky.moonAge,
                        isMoonMirrored: shown.sky.isMoonMirrored, phase: isCalm ? 0 : ripple(at: context.date))
        }
        // It moves by itself, frame by frame. Only its place on the page follows the page.
        .transaction { $0.animation = nil }
        .geometryGroup()
        .onChange(of: Moment(run: run, sky: sky, isFull: isFull)) { _, new in
            let now = Date.now, from = pose(shown, at: now)
            shown = new
            guard !isCalm, from.isFar(from: target(new, at: now)) else { return }
            glide = Glide(from: from, start: now)
        }
        .task(id: glide?.start) {
            guard glide != nil else { return }
            try? await Task.sleep(for: .seconds(Glide.time + 0.05))
            if !Task.isCancelled { glide = nil }
        }
    }

    private func target(_ moment: Moment, at now: Date) -> Pose {
        let sky = moment.sky, moon = sky.hasMoon ? 1.0 : 0
        if let run = moment.run { return Pose(progress: run.progress(at: now), lift: 0, full: 0, moon: moon) }
        return Pose(progress: sky.place, lift: 119 * sky.height - 45, full: moment.isFull ? 1 : 0, moon: moon)
    }

    private func pose(_ moment: Moment, at now: Date) -> Pose {
        let target = target(moment, at: now)
        guard let glide else { return target }
        let part = min(1, max(0, now.timeIntervalSince(glide.start) / Glide.time))
        return glide.from.mixed(with: target, by: part * part * part * (part * (part * 6 - 15) + 10))
    }

    /// Counted from the start of the task, which moves along with a pause. So the ripple goes on where it stopped.
    private func ripple(at date: Date) -> Double {
        guard let run = shown.run else { return 0 }
        return ((run.pausedAt ?? date).timeIntervalSince(run.startedAt) * 1.4).truncatingRemainder(dividingBy: 2 * .pi)
    }
}

/// The moon as it is tonight: a thin crescent, a half or a full one.
private struct MoonView: View {
    let age: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.5), .white.opacity(0.14), .white.opacity(0)], center: .center, startRadius: 24, endRadius: 130))
                .frame(width: 260, height: 260)
            Circle().fill(.white.opacity(0.2)).frame(width: 66, height: 66)
            LitMoon(age: age)
                .fill(LinearGradient(colors: [Palette.dynamic(0xFFFFFF, 0xFFFDF5), Palette.dynamic(0xF3F1FA, 0xDCE0F2)], startPoint: .top, endPoint: .bottom))
                .frame(width: 66, height: 66)
        }
    }
}

private struct LitMoon: Shape {
    let age: Double

    func path(in rect: CGRect) -> Path {
        let radius = Double(rect.width) / 2, isGrowing = age < 0.5
        // A new moon can't be seen, so it stays a thin crescent.
        let edge = min(0.78, cos(2 * .pi * age))
        func point(_ step: Int, _ reach: Double) -> CGPoint {
            let angle = Double(step) / 40 * .pi
            let x = sin(angle) * radius * reach
            return CGPoint(x: Double(rect.midX) + (isGrowing ? x : -x), y: Double(rect.midY) - cos(angle) * radius)
        }
        return Path { path in
            path.move(to: point(0, 1))
            for step in 1...40 { path.addLine(to: point(step, 1)) }
            for step in (0..<40).reversed() { path.addLine(to: point(step, edge)) }
            path.closeSubpath()
        }
    }
}

// MARK: Status bar

extension View {
    /// Blurs what scrolls under the clock, so the two never run into each other.
    /// `isDeep` is for a page that is light on a dark iPhone, where the clock stays white.
    func coversStatusBar(isDeep: Bool = false) -> some View { modifier(StatusBarCover(isDeep: isDeep)) }
}

private struct StatusBarCover: ViewModifier {
    let isDeep: Bool
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 8 } action: { _, now in scrolled = now }
            .overlay(alignment: .top) {
                Color.clear
                    .frame(height: 16)
                    .frame(maxWidth: .infinity)
                    .background(DawnColors.deepBar.opacity(isDeep ? 0.94 : 0), ignoresSafeAreaEdges: .top)
                    .background(.ultraThinMaterial, ignoresSafeAreaEdges: .top)
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                            .ignoresSafeArea(edges: .top)
                    }
                    .allowsHitTesting(false)
                    .opacity(scrolled ? 1 : 0)
                    .animation(.easeInOut(duration: 0.2), value: scrolled)
                    .accessibilityHidden(true)
            }
    }
}

// MARK: Motion

enum Motion {
    /// For what changes behind a closing sheet: it waits until there is something to see. The change itself is saved at once.
    static let behindSheet = Animation.smooth(duration: 0.45).delay(0.22)
    /// Something ticked drops into the light, and the line makes room for it.
    static let drop = Animation.spring(duration: 0.62, bounce: 0.14)
}

extension AnyTransition {
    /// One thing in place of another.
    @MainActor static func swap(_ reduceMotion: Bool) -> AnyTransition { reduceMotion ? .opacity : AnyTransition(.blurReplace) }
    /// A row, a card or a section that comes or goes between others: it settles into the room they make for it.
    static func settle(_ reduceMotion: Bool) -> AnyTransition { reduceMotion ? .opacity : .scale(scale: 0.93).combined(with: .opacity) }
    /// Something small that comes or goes on its own.
    static func pop(_ reduceMotion: Bool) -> AnyTransition { reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity) }
    /// A row that comes flying is all there from the start. One that goes fades under the copy that flies away.
    static func flight(_ reduceMotion: Bool) -> AnyTransition { reduceMotion ? .opacity : .asymmetric(insertion: .scale(scale: 1), removal: .opacity) }
}

/// Gives way a little under the finger.
struct PressStyle: ButtonStyle {
    var scale = 0.97
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
    static func press(_ scale: Double) -> PressStyle { PressStyle(scale: scale) }
}

// MARK: Buttons

/// The big buttons. Their corners give a little while they are pressed.
struct MorphButtonStyle: ButtonStyle {
    enum Kind { case main, tonal }
    var kind: Kind = .main
    var height: CGFloat = 64
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: height)
            .foregroundStyle(kind == .main ? Palette.onInk : Palette.toneInk)
            .background(kind == .main ? Palette.ink : Palette.tone, in: CornerShape(corners.button(height: Double(height), isPressed: configuration.isPressed)))
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: configuration.isPressed)
    }
}

/// A round glass button with one symbol.
struct GlassIconButton: View {
    let title: LocalizedStringKey
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 46, height: 46)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(title)
    }
}
