import SwiftUI
import DawnlineCore

extension DawnArc {
    func path(top: Double) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: y(at: 0, top: top)))
            for x in stride(from: 6, through: width + 6, by: 6) { path.addLine(to: CGPoint(x: x, y: y(at: x, top: top))) }
        }
    }

    /// Everything on one side of it, on a page this high.
    func side(top: Double, isBelow: Bool, height: Double) -> Path {
        var side = path(top: top)
        let end = isBelow ? max(height, top) + 80 : min(0, top) - 80
        side.addLine(to: CGPoint(x: width + 6, y: end))
        side.addLine(to: CGPoint(x: 0, y: end))
        side.closeSubpath()
        return side
    }
}

/// Cuts words off at the line. The sun belongs to the day, so what stands in front of it is dark and can be read.
struct DawnCut: View {
    let top: Double
    let isBelow: Bool
    var sun: Spot?

    private struct Side: Shape {
        let top: Double
        let isBelow: Bool
        func path(in rect: CGRect) -> Path { DawnArc(width: Double(rect.width)).side(top: top, isBelow: isBelow, height: Double(rect.height)) }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Side(top: top, isBelow: isBelow)
            if let sun { Circle().frame(width: 46, height: 46).position(x: sun.x, y: sun.y) }
        }
    }
}

/// The colours of both sides.
@MainActor enum DawnColors {
    private static func stops(_ list: [(UInt32, Double)]) -> [Gradient.Stop] { list.map { .init(color: Color(RGB($0.0)), location: $0.1) } }

    static let night = stops([(0x04060F, 0), (0x0A1029, 0.45), (0x141B42, 0.78), (0x1E2456, 1)])
    /// From the line downwards, over 300 points.
    static let day = stops([(0xFFD9AE, 0), (0xFFEBD3, 0.2), (0xFFF7EE, 0.5), (0xFFFFFF, 1)])
    /// Softer, for someone whose iPhone is dark.
    static let softDay = stops([(0xF6CB9A, 0), (0xF3DDC2, 0.2), (0xF1E7DA, 0.5), (0xF0E9E0, 1)])
    /// Lies over a page of the day on a dark iPhone, and makes its white exactly as soft as the land above.
    static let veil = Color(RGB(0x9B6C30)).opacity(0.15)
    /// The sky of such a page: deep at the top, so that the clock can be read on it, and clear under the veil.
    static let deepSky: [Gradient.Stop] = [(0x1C5CB9, 0.7, 0), (0x1C5CB9, 0.6, 0.08), (0x1F6ED8, 0.32, 0.21), (0x2F7AE0, 0.14, 0.37), (0x2F7AE0, 0, 0.62)]
        .map { .init(color: Color(RGB($0.0)).opacity($0.1), location: $0.2) }
    /// The sky behind the comet by day, in the colours of the other tabs.
    static func cometDay(_ phase: Sky.Phase, isSoft: Bool) -> [Color] {
        let colours: (UInt32, UInt32) = switch phase {
        case .dawn: isSoft ? (0x5479C2, 0xDCC8DA) : (0xA0B4E2, 0xDCCFE0)
        case .dusk: isSoft ? (0x4E70C0, 0xE0BBD4) : (0x9CA0DA, 0xE3BBD0)
        case .morning: isSoft ? (0x4079C8, 0xC3D4EC) : (0x98C2F4, 0xD3E2F6)
        case .day, .night: isSoft ? (0x3F78CC, 0x9FC4EE) : (0x7FBBF8, 0xC4E0FF)
        }
        return [Color(RGB(colours.0)), Color(RGB(colours.1))]
    }
    /// Behind the clock once such a page has been scrolled.
    static let deepBar = Color(RGB(0x4376BC))
    /// White under the veil.
    static let softGround = Color(RGB(0xF0E9E0))
    /// Lamplight, for a routine that brings the light while it is dark outside.
    static let lamplight = stops([(0xD08A56, 0), (0x8E5439, 0.06), (0x573529, 0.2), (0x35252A, 0.48), (0x211920, 1)])
    /// The land in the evening, over 420 points.
    static let dusk = stops([(0x4A3270, 0), (0x241F52, 0.17), (0x111838, 0.48), (0x090D22, 1)])

    // The to-do page is calmer, and its day is not quite white, so that cards can be seen on it.
    static let nightPage = Color(RGB(0x10163A)), dayPage = Color(RGB(0xF7F4F0)), softPage = Color(RGB(0xECE5DC)), lampPage = Color(RGB(0x231A1F))
    static let land = stops([(0xFFD9AE, 0), (0xFFE9D0, 0.2), (0xFBF1E6, 0.5), (0xF7F4F0, 1)])
    static let softLand = stops([(0xF6CB9A, 0), (0xF1DABD, 0.2), (0xEFE3D3, 0.5), (0xECE5DC, 1)])
    static let lampLand = stops([(0xF0AE76, 0), (0xA5633F, 0.05), (0x5E3A2F, 0.17), (0x372629, 0.45), (0x231A1F, 1)])

    /// The light above the line, from its edge up. `strength` is around 1.
    static func air(_ strength: Double) -> [Gradient.Stop] {
        [(0xFFD6A0, 0.95, 0), (0xFFA058, 0.82, 0.03), (0xF4685C, 0.55, 0.09), (0xBE4A8C, 0.34, 0.2), (0x6246BE, 0.17, 0.42), (0x3C46BE, 0.06, 0.7), (0x323CAA, 0, 1)]
            .map { .init(color: Color(RGB($0.0)).opacity(min(1, $0.1 * strength)), location: $0.2) }
    }
}

/// What lies below the line on the to-do page.
enum DawnGround {
    case day
    /// Softer, for someone whose iPhone is dark.
    case soft
    /// The same in the evening: lamplight instead of daylight, so that nothing glares in a dark room.
    case lamp

    var scheme: ColorScheme { self == .lamp ? .dark : .light }
    var cards: CardGround { self == .lamp ? .lamp : .page }
    @MainActor var page: Color {
        switch self {
        case .day: DawnColors.dayPage
        case .soft: DawnColors.softPage
        case .lamp: DawnColors.lampPage
        }
    }
    @MainActor var stops: [Gradient.Stop] {
        switch self {
        case .day: DawnColors.land
        case .soft: DawnColors.softLand
        case .lamp: DawnColors.lampLand
        }
    }
}

/// Always the same stars, wherever night is.
enum NightStars {
    static let all: [(x: Double, y: Double, size: Double, light: Double, pace: Double, start: Double)] = {
        var seed: UInt64 = 20_261_224
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 40) / Double(1 << 24)
        }
        return (0..<110).map { _ in
            let size = next()
            return (next(), next(), 0.45 + size * size * size * 1.15, 0.35 + next() * 0.6, 0.6 + next() * 1.6, next() * 6.3)
        }
    }()
}

@MainActor extension GraphicsContext {
    /// `near` says how much of a star is seen at a place, 0 to 1. Close to the line the light hides them.
    func paintStars(on size: CGSize, seconds: Double, near: (Double, Double) -> Double) {
        for star in NightStars.all {
            let x = star.x * Double(size.width), y = star.y * Double(size.height), part = near(x, y)
            guard part > 0 else { continue }
            let light = star.light * part * (0.72 + 0.28 * sin(seconds * star.pace + star.start))
            fill(Path(ellipseIn: CGRect(x: x - star.size, y: y - star.size, width: star.size * 2, height: star.size * 2)), with: .color(.white.opacity(light)))
        }
    }

    func paintSun(at spot: Spot, radius: Double) {
        let box = CGRect(x: spot.x - radius, y: spot.y - radius, width: radius * 2, height: radius * 2)
        let colours = Gradient(colors: [Color(RGB(0xFFFDF6)), Color(RGB(0xFFE7B4)), Color(RGB(0xFFC970))])
        fill(Path(ellipseIn: box), with: .radialGradient(colours, center: CGPoint(x: spot.x, y: spot.y - radius * 0.28), startRadius: radius * 0.08, endRadius: radius * 1.1))
    }

    /// A round light that gets weaker outwards.
    func paintGlow(_ colour: UInt32, at spot: Spot, radius: Double, opacity: Double) {
        guard opacity > 0, radius > 0 else { return }
        let colour = Color(RGB(colour)), stops: [Gradient.Stop] = [.init(color: colour.opacity(opacity), location: 0), .init(color: colour.opacity(opacity * 0.42), location: 0.2), .init(color: colour.opacity(opacity * 0.13), location: 0.5), .init(color: colour.opacity(0), location: 1)]
        fill(Path(ellipseIn: CGRect(x: spot.x - radius, y: spot.y - radius, width: radius * 2, height: radius * 2)),
             with: .radialGradient(Gradient(stops: stops), center: CGPoint(x: spot.x, y: spot.y), startRadius: 4, endRadius: radius))
    }

    /// The line itself with the light around it, brightest where the sun is. `up` is how much of the sun is there.
    func paintLine(_ arc: DawnArc, top: Double, sun: Double, up: Double, flash: Double) {
        let width = arc.width, path = arc.path(top: top), warm = Color(RGB(0xFFAA60))
        // It is part of a circle, so one round gradient makes all of its glow. A blur looks the same and takes much longer.
        let reach = (11 + 17 * max(0, flash)) * min(1, width / 402), low = arc.y(at: 0, top: top)
        let glow: [Gradient.Stop] = [.init(color: warm.opacity(0), location: 0), .init(color: warm.opacity(0.1), location: 0.25), .init(color: warm.opacity(0.4 + 0.25 * max(0, flash)), location: 0.5),
                                     .init(color: warm.opacity(0.1), location: 0.75), .init(color: warm.opacity(0), location: 1)]
        let around = CGRect(x: 0, y: top - reach, width: width, height: low - top + reach * 2)
        fill(Path(around), with: .radialGradient(Gradient(stops: glow), center: CGPoint(x: width / 2, y: top + arc.radius), startRadius: arc.radius - reach, endRadius: arc.radius + reach))
        func across(_ list: [(UInt32, Double, Double)]) -> Shading {
            .linearGradient(Gradient(stops: list.map { .init(color: Color(RGB($0.0)).opacity($0.1), location: $0.2) }), startPoint: .zero, endPoint: CGPoint(x: width, y: 0))
        }
        let line = 2.4 + 2 * flash, place = min(0.86, max(0.14, sun / width)), up = min(1, max(0, up))
        stroke(path, with: across([(0xFFB068, 0.7, 0), (0xFFCB94, 0.95, 0.5), (0xFFB068, 0.6, 1)]), lineWidth: line)
        if up > 0 { stroke(path, with: across([(0xFFFBF0, 0, 0), (0xFFFBF0, 0, place - 0.13), (0xFFFBF0, up, place), (0xFFFBF0, 0, place + 0.13), (0xFFFBF0, 0, 1)]), lineWidth: line) }
    }
}

// MARK: The to-do page

/// The sky of the hour, the same on every tab. It stays where it is while the page scrolls, and goes over into the page below.
struct HourSky: View {
    @Environment(AppModel.self) private var model
    /// Whether the iPhone itself is dark. The day is a little softer then.
    let isSoft: Bool

    var body: some View {
        let page = model.skyPage(isSoft ? .dark : .light)
        SkyView(phase: model.sky.phase)
            .overlay { if isSoft, !model.isDark { LinearGradient(stops: DawnColors.deepSky, startPoint: .top, endPoint: .bottom).overlay(DawnColors.veil) } }
            .overlay { LinearGradient(stops: [.init(color: page.opacity(0), location: 0.3), .init(color: page, location: 0.74)], startPoint: .top, endPoint: .bottom) }
            .environment(\.colorScheme, model.outside)
            .accessibilityHidden(true)
    }
}

/// The line on the to-do page, with the light above it and the land below. It takes whatever room the page has left.
struct DawnEdge: View {
    /// How far its highest point is above the end of its room.
    nonisolated static let foot = 30.0
    /// Everything is done: the line has left the screen, and the land takes all of it.
    let isDay: Bool
    let land: DawnGround
    /// How many things lie in the light. The line flashes when one more lands in it.
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landings = 0

    private struct Pose { var flash = 0.0 }

    var body: some View {
        Color.clear
            .onChange(of: count) { old, new in if new > old, !reduceMotion, !TestSupport.isCalm { landings += 1 } }
            .frame(maxWidth: .infinity, minHeight: isDay ? 0 : 124, maxHeight: isDay ? 0 : .infinity)
            .overlay(alignment: .bottom) {
                Color.clear.frame(height: 0).overlay(alignment: .top) {
                    // The two overlap a little. Between two pixels, the night behind them would show as a thin line while they move.
                    VStack(spacing: -2) {
                        KeyframeAnimator(initialValue: Pose(), trigger: landings) { EdgePicture(land: land, flash: $0.flash) } keyframes: { _ in
                            KeyframeTrack(\.flash) {
                                LinearKeyframe(0, duration: 0.24)
                                LinearKeyframe(1, duration: 0.1)
                                CubicKeyframe(0, duration: 0.9)
                            }
                        }
                        .frame(height: EdgePicture.height)
                        // The land goes on below, however long the page is.
                        land.page.frame(height: 6000)
                    }
                    .offset(y: -EdgePicture.line - Self.foot - (isDay ? 150 : 0))
                    // At night the lamp goes out once all is done, and the sky of the other tabs is back.
                    .opacity(isDay && land == .lamp ? 0 : 1)
                    .animation(.easeInOut(duration: 0.8).delay(isDay ? 0.5 : 0), value: isDay)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The sky over a page that is all day, on a dark iPhone. The clock stays white there, so it is deep at the top and clear above the sun.
struct SoftSky: View {
    /// Colours, and how far each of them is from the top of the screen.
    private static let colours: [(UInt32, Double)] = [(0x4674B0, 0), (0x5F89C0, 50), (0x93B0D6, 90), (0xBACDE4, 130), (0xD6DFE8, 200), (0xEAE2D6, 280), (0xECE5DC, height)]
    private static let height = 380.0

    var body: some View {
        let stops: [Gradient.Stop] = Self.colours.map { colour, place in .init(color: Color(RGB(colour)).opacity(place < Self.height ? 1 : 0), location: place / Self.height) }
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
            .frame(height: CGFloat(Self.height))
            // It goes on above, for when the page is pulled down.
            .background(alignment: .top) { Color(RGB(0x4674B0)).frame(height: 600).offset(y: -599) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct EdgePicture: View {
    static let line = 270.0, height = 640.0
    let land: DawnGround
    let flash: Double

    var body: some View {
        Canvas { context, size in
            let width = Double(size.width), arc = DawnArc(width: width), top = Self.line, middle = CGPoint(x: width / 2, y: top + arc.radius), sun = Spot(width / 2, top - 5)
            var sky = context
            sky.clip(to: arc.side(top: top, isBelow: false, height: Self.height))
            sky.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(Gradient(stops: DawnColors.air(0.72 + 0.4 * flash)), center: middle, startRadius: arc.radius - 2, endRadius: arc.radius + 230))
            sky.paintGlow(0xFFD9A0, at: sun, radius: 200 + 40 * flash, opacity: 0.7 + 0.3 * flash)
            sky.paintSun(at: sun, radius: SunLeap.size)
            context.fill(arc.side(top: top, isBelow: true, height: Self.height),
                         with: .linearGradient(Gradient(stops: land.stops), startPoint: CGPoint(x: 0, y: top - 4), endPoint: CGPoint(x: 0, y: top + 300)))
            context.paintLine(arc, top: top, sun: width / 2, up: 1, flash: flash)
        }
    }
}

/// The first time a new kind of shape is drawn, iOS has to get ready for it, and everything that moves stops for that long.
/// So each kind is drawn once behind the first page, right after the app opened and while nothing moves. The first night then falls without a stop, and the first sun does not stop in the air.
struct DrawingWarmUp: View {
    /// Once is enough for as long as the app is open.
    private static var isDone = false
    @State private var isOn = false

    var body: some View {
        ZStack {
            if isOn {
                ZStack {
                    // Night over the land, words that the line cuts through, and a sun that jumps.
                    DawnScene(top: 110, here: 1, sun: Spot(110, 104), up: 1, glow: 1, flash: 0, promise: 0.5, isEvening: false, isSoft: false, isLamp: false)
                    DawnStars(top: 110, isBelow: false, seconds: 0)
                    BigNumber(text: "0:00", size: 80).shadow(color: .black.opacity(0.4), radius: 5).mask { DawnCut(top: 50, isBelow: false) }.opacity(0.9)
                    Canvas { context, _ in
                        let leap = SunLeap(from: Spot(40, 100), to: Spot(110, 100))
                        for time in [0.4, SunLeap.landing + 0.12] { context.paint(leap.marks(at: time)) }
                        context.paint(SunRise.marks(at: 0.5, around: Spot(110, 100)))
                        context.paintSun(at: Spot(110, 100), radius: SunLeap.size)
                    }
                }
                .frame(width: 220, height: 200)
                // So that nothing of it shines through while one page fades into another.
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

extension DawnClock {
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

// MARK: What follows from it

extension AppModel {
    /// With very large text the pages scroll, and stay as they were.
    func usesDawn(_ typeSize: DynamicTypeSize) -> Bool { data.look == .dawn && !typeSize.isAccessibilitySize }

    /// The running task of Ink fills the screen, so it has no room to scroll either.
    func usesInk(_ typeSize: DynamicTypeSize) -> Bool { data.look == .ink && !typeSize.isAccessibilitySize }

    /// `scheme` is that of the phone.
    func land(_ scheme: ColorScheme) -> DawnGround { isDark ? .lamp : scheme == .dark ? .soft : .day }

    var isRunning: Bool {
        guard let run else { return false }
        return !run.isOver
    }
    /// The routine is over, and its last task was done.
    var isLastDone: Bool {
        guard let run, run.isOver else { return false }
        return run.finished.contains(run.current.id)
    }
    /// It began by day or early in the morning, and it is dark outside: what is done lies in lamplight then, not in daylight.
    func isLampRun(_ scheme: ColorScheme) -> Bool { !isEveningRun && land(scheme) == .lamp }
    /// It was started after sunset, so its light goes out.
    var isEveningRun: Bool { data.isEveningRun(endedAt: run?.endedAt ?? TestSupport.skyTime(calendar) ?? .now, calendar: calendar) }

    /// After sunset the clock of the iPhone and all that opens go dark with the tabs, on a light iPhone too.
    var nightScheme: ColorScheme? { data.look == .ink || data.look == .dawn && isDark ? .dark : nil }
    /// Every tab is as light as it is outside: day while the sun is up, night once it has set.
    var outside: ColorScheme { isDark ? .dark : .light }
    /// What all tabs end in below the sky.
    func skyPage(_ scheme: ColorScheme) -> Color { isDark ? DawnColors.nightPage : scheme == .dark ? DawnColors.softPage : DawnColors.dayPage }
}
