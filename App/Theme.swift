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
    static let quietInk = dynamic(0x6E6E75, 0xA2A2AA)
    static let tone = dynamic(0xFFE3CB, 0x54321A)
    static let toneInk = dynamic(0x5A2700, 0xFFDCC0)
    static let add = dynamic(0xFFB273, 0xFFA45C)
    static let addInk = dynamic(0x3D1A00, 0x3D1A00)
    static let line = dynamic(0xFF9238, 0xFF9A45)
    static let tick = dynamic(0xD9660F, 0xE8782A)
    static let water = dynamic(0x1677E8, 0x4C9BFF)
    static let waterEmpty = dynamic(0xD5D8E0, 0x3A3D45)
    static let skyTop = dynamic(0xCFE2FB, 0x1A2A40)
    static let dawnTop = dynamic(0xFFE6CC, 0x3A2616)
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
    /// 0 before sunrise, 1 morning, 2 day.
    let stage: Int

    private static let dawn = [Palette.dynamic(0xA9BBE6, 0x182345), Palette.dynamic(0xD9CBE0, 0x43375C), Palette.dynamic(0xFFD9B5, 0x8A573F)]
    private static let morning = [Palette.dynamic(0xA5CBF7, 0x17335A), Palette.dynamic(0xDBE6F7, 0x3A5275), Palette.dynamic(0xFFECCF, 0x86694C)]
    private static let day = [Palette.dynamic(0x8EC5FF, 0x123B68), Palette.dynamic(0xCDE5FF, 0x2C5985), Palette.dynamic(0xF6FAFF, 0x5F7F9E)]

    var body: some View {
        ZStack {
            layer(Self.dawn)
            layer(Self.morning).opacity(stage >= 1 ? 1 : 0)
            layer(Self.day).opacity(stage >= 2 ? 1 : 0)
        }
        .animation(.easeInOut(duration: 1.6), value: stage)
        .accessibilityHidden(true)
    }

    private func layer(_ colors: [Color]) -> some View {
        LinearGradient(stops: [
            .init(color: colors[0], location: 0),
            .init(color: colors[1], location: 0.45),
            .init(color: colors[2], location: 0.84)
        ], startPoint: .top, endPoint: .bottom)
    }
}

struct HorizonView: View {
    var progress: Double
    var phase: Double = 0
    /// The whole sun is up, once the morning is done.
    var risen = false

    var body: some View {
        GeometryReader { geo in
            let width = Double(geo.size.width)
            let horizon = Horizon(width: width)
            let x = horizon.sunX(progress: progress)
            ZStack(alignment: .topLeading) {
                sun.position(x: x, y: horizon.y(at: x) - (risen ? 74 : 0))
                GroundShape().fill(Palette.ground)
                RippleLine(end: risen ? width : x, phase: phase)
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

// MARK: Status bar

extension View {
    /// Blurs what scrolls under the clock, so the two never run into each other.
    func coversStatusBar() -> some View { modifier(StatusBarCover()) }
}

private struct StatusBarCover: ViewModifier {
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 8 } action: { _, now in scrolled = now }
            .overlay(alignment: .top) {
                Color.clear
                    .frame(height: 16)
                    .frame(maxWidth: .infinity)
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

// MARK: Buttons

/// Google's touch on an Apple button: a pill that squares off while it is pressed.
struct MorphButtonStyle: ButtonStyle {
    enum Kind { case main, tonal }
    var kind: Kind = .main
    var height: CGFloat = 64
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
            .background(kind == .main ? Palette.ink : Palette.tone, in: .rect(cornerRadius: configuration.isPressed ? 18 : height / 2))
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
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(title)
    }
}
