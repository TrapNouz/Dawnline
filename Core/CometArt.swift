import Foundation

/// A place in a drawing. y goes down.
public struct Spot: Equatable, Sendable {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }
}

public struct RGB: Hashable, Sendable {
    public var red: Double, green: Double, blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
    public init(_ hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    func mixed(with other: RGB, by part: Double) -> RGB {
        RGB(red: mix(red, other.red, part), green: mix(green, other.green, part), blue: mix(blue, other.blue, part))
    }
    public static let white = RGB(0xFFFFFF)
    public var hex: UInt32 { UInt32((red * 255).rounded()) << 16 | UInt32((green * 255).rounded()) << 8 | UInt32((blue * 255).rounded()) }
    /// For a dark screen, behind light words.
    public var darker: RGB { mixed(with: RGB(0x101014), by: 0.62) }
}

/// One simple shape. The app paints them in order, and knows nothing about comets.
public enum Mark: Equatable, Sendable {
    /// A soft round light, strongest in the middle. One that adds makes what is under it brighter.
    case light(RGB, at: Spot, radius: Double, opacity: Double, adds: Bool)
    case disc(RGB, at: Spot, radius: Double, opacity: Double)
    /// `edge` is how strong its white outline is.
    case shape([Spot], RGB, opacity: Double, edge: Double, width: Double)
    /// Four points, with sides that bend inwards.
    case star(RGB, at: Spot, radius: Double, turn: Double, bend: Double, opacity: Double)
    case line(RGB, from: Spot, to: Spot, width: Double, opacity: Double)
    case ring(RGB, at: Spot, across: Double, up: Double, width: Double, opacity: Double)
    /// A thin white wedge that fades out.
    case ray(at: Spot, angle: Double, length: Double, width: Double, opacity: Double)
}

func mix(_ a: Double, _ b: Double, _ part: Double) -> Double { a + (b - a) * part }
func limit(_ value: Double, _ low: Double = 0, _ high: Double = 1) -> Double { min(high, max(low, value)) }
/// Fast first, then slower.
func easeOut(_ part: Double) -> Double { 1 - pow(1 - limit(part), 3) }
/// Slow at both ends.
func easeBoth(_ part: Double) -> Double {
    let part = limit(part)
    return part * part * (3 - 2 * part)
}
let turn = Double.pi * 2

/// The same every time for the same seed, so films and tests can be compared.
struct Dice: Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 2_862_933_555_777_941_757 &+ 3_037_000_493 }
    /// 0 up to 1.
    mutating func roll() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 40) / Double(1 << 24)
    }
    mutating func roll(_ low: Double, _ high: Double) -> Double { mix(low, high, roll()) }
    /// How often something that happens `rate` times a second happens now.
    mutating func count(_ rate: Double, _ seconds: Double) -> Int {
        let wanted = rate * seconds
        return Int(wanted) + (roll() < wanted - wanted.rounded(.down) ? 1 : 0)
    }
}

/// A body with flat sides, turned in space. Every side catches the light on its own.
struct Solid: Sendable {
    /// From its shadow to its brightest side.
    struct Look: Sendable {
        let dark: RGB, middle: RGB, bright: RGB
        init(_ dark: UInt32, _ middle: UInt32, _ bright: UInt32) {
            self.dark = RGB(dark)
            self.middle = RGB(middle)
            self.bright = RGB(bright)
        }
        init(dark: RGB, middle: RGB, bright: RGB) {
            self.dark = dark
            self.middle = middle
            self.bright = bright
        }
        func mixed(with other: Look, by part: Double) -> Look {
            Look(dark: dark.mixed(with: other.dark, by: part), middle: middle.mixed(with: other.middle, by: part), bright: bright.mixed(with: other.bright, by: part))
        }
        func colour(lit: Double) -> RGB { lit < 0.55 ? dark.mixed(with: middle, by: lit / 0.55) : middle.mixed(with: bright, by: (lit - 0.55) / 0.45) }

        static let ice = Look(0x4F78DA, 0x93C4FF, 0xFFFFFF)
        static let lilac = Look(0x6573D2, 0xAEBAFF, 0xFFFFFF)
        static let dawn = Look(0xF0826E, 0xFFC094, 0xFFFAF2)
        static let stone = Look(0x41435F, 0x777A9E, 0xB4B7D6)
        static let hot = Look(0x6D3F4C, 0xE07A4C, 0xFFD09A)
        static let aurora = Look(0x1F8F7F, 0x6FE0B8, 0xFBFFFB)
    }

    let corners: [SIMD3<Double>]
    let sides: [[Int]]

    static let gem: Solid = {
        var corners: [SIMD3<Double>] = [[0, -1, 0], [0, 1.06, 0]]
        for (radius, height) in [(0.56, -0.36), (0.5, 0.4)] {
            for index in 0..<6 {
                let angle = Double(index) * turn / 6
                corners.append([cos(angle) * radius, height, sin(angle) * radius])
            }
        }
        var sides: [[Int]] = []
        for index in 0..<6 {
            let next = (index + 1) % 6
            sides += [[0, 2 + index, 2 + next], [2 + index, 2 + next, 8 + next, 8 + index], [1, 8 + index, 8 + next]]
        }
        return Solid(corners: corners, sides: sides)
    }()

    static let rock: Solid = {
        let p = 1.618, uneven = [1, 0.86, 1.1, 0.93, 1.06, 0.88, 1.02, 1.12, 0.9, 1.05, 0.95, 1.08]
        let corners: [SIMD3<Double>] = [[-1, p, 0], [1, p, 0], [-1, -p, 0], [1, -p, 0], [0, -1, p], [0, 1, p], [0, -1, -p], [0, 1, -p], [p, 0, -1], [p, 0, 1], [-p, 0, -1], [-p, 0, 1]]
        let sides = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
                     [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
        return Solid(corners: zip(corners, uneven).map { $0 * (0.53 * $1) }, sides: sides)
    }()

    private static let sun: SIMD3<Double> = [-0.45, -0.62, 0.64]

    func marks(at spot: Spot, size: Double, turned angle: Double, leaning lean: Double, tilted tilt: Double, _ look: Look, edge: Double = 0) -> [Mark] {
        let points = corners.map { corner -> SIMD3<Double> in
            let x = corner.x * cos(angle) + corner.z * sin(angle)
            var z = corner.z * cos(angle) - corner.x * sin(angle)
            let y = corner.y * cos(lean) - z * sin(lean)
            z = corner.y * sin(lean) + z * cos(lean)
            return [x * cos(tilt) - y * sin(tilt), x * sin(tilt) + y * cos(tilt), z]
        }
        return sides.compactMap { side in
            let a = points[side[0]], u = points[side[1]] - a, w = points[side[2]] - a
            var out: SIMD3<Double> = [u.y * w.z - u.z * w.y, u.z * w.x - u.x * w.z, u.x * w.y - u.y * w.x]
            let middle = side.reduce(SIMD3<Double>()) { $0 + points[$1] }
            if (out * middle).sum() < 0 { out = -out }
            // Turned away from us.
            guard out.z > 0 else { return nil }
            let lit = limit(0.36 + (out * Self.sun).sum() / (out * out).sum().squareRoot() * 0.6)
            return .shape(side.map { Spot(spot.x + points[$0].x * size, spot.y + points[$0].y * size) }, look.colour(lit: lit),
                          opacity: 1, edge: edge, width: max(0.5, size * 0.014))
        }
    }
}

public extension Stage {
    /// The colours it has in the tab bar, and those of its sky from top to bottom.
    var highlight: RGB { colours[0] }
    var text: RGB { colours[1] }
    var glow: RGB { colours[2] }
    var shine: RGB { colours[3] }
    var skyTop: RGB { colours[4] }
    var skyBottom: RGB { colours[5] }

    private var colours: [RGB] {
        switch self {
        case .stardust: Self.table[0]
        case .meteor: Self.table[1]
        case .comet: Self.table[2]
        case .brightComet: Self.table[3]
        case .starShard: Self.table[4]
        case .crystal: Self.table[5]
        case .dawnCrystal: Self.table[6]
        }
    }

    private static let table: [[RGB]] = [
        [0xE0E1F0, 0x3B3E66, 0x8D92C6, 0xC9CBE6, 0x12142B, 0x2A2C55],
        [0xFFD8C6, 0x8A3210, 0xFF6F3C, 0xFFB27A, 0x171A3A, 0x4A3A68],
        [0xFFE2B4, 0x7A4300, 0xFFA33D, 0xFFD591, 0x1B2350, 0xB87A8C],
        [0xD3E4FF, 0x1B4891, 0x6EA3FF, 0xBCD6FF, 0x23367A, 0x9D7BB0],
        [0xE0E0FF, 0x4047A8, 0x8F9BFF, 0xCCD2FF, 0x3557A8, 0xD79CB4],
        [0xCBE5FF, 0x0E5188, 0x57A8FF, 0xB4DBFF, 0x5A86D6, 0xF6C1A8],
        [0xFFDCCB, 0x933B1E, 0xFF9A78, 0xFFD9A8, 0x8DBCF5, 0xFFDFB4]
    ].map { $0.map { RGB($0) } }
}
