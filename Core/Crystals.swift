import Foundation

/// The crystals after level 50. The first is the Dawn Crystal; each one that is finished becomes a sun, and the next begins in another colour.
public struct Crystal: Equatable, Sendable {
    /// Counts from 0.
    public let number: Int
    public init(_ number: Int = 0) { self.number = max(0, number) }

    /// As many colours as there are. After that they come round again.
    public static let count = kinds.count

    private struct Kind: Sendable {
        let look: Solid.Look
        let highlight: RGB, text: RGB, glow: RGB, shine: RGB
        /// The colours of its trail, from new to old.
        let lights: [RGB]

        init(_ dark: UInt32, _ middle: UInt32, _ bright: UInt32, highlight: UInt32, text: UInt32, glow: UInt32, shine: UInt32, lights: [UInt32]) {
            look = Solid.Look(dark, middle, bright)
            self.highlight = RGB(highlight)
            self.text = RGB(text)
            self.glow = RGB(glow)
            self.shine = RGB(shine)
            self.lights = lights.map { RGB($0) }
        }
    }
    private static let kinds = [
        // Dawn, aurora, amethyst, rose, sapphire, amber.
        Kind(0xF0826E, 0xFFC094, 0xFFFAF2, highlight: 0xFFDCCB, text: 0x933B1E, glow: 0xFF9A78, shine: 0xFFD9A8, lights: [0xFFC46B, 0xFF9A78, 0xFF86A8, 0xC79BFF, 0x86B4FF]),
        Kind(0x1F8F7F, 0x6FE0B8, 0xFBFFFB, highlight: 0xC9F3E3, text: 0x0E5E4B, glow: 0x4FD3A8, shine: 0xB9F5DE, lights: [0xB8F28A, 0x5FE0A8, 0x3CC9C0, 0x5AA8F0, 0x9C8CFF]),
        Kind(0x6A4BC4, 0xB79BFF, 0xFBF8FF, highlight: 0xE6DBFF, text: 0x4A2FA0, glow: 0xA07BFF, shine: 0xD9C8FF, lights: [0xF0A8FF, 0xC48BFF, 0x9A7BFF, 0x7C8CFF, 0x7FC4FF]),
        Kind(0xC43F6E, 0xFF9DBB, 0xFFF7FA, highlight: 0xFFD6E2, text: 0x97224E, glow: 0xFF7BA3, shine: 0xFFC4D6, lights: [0xFFC08A, 0xFF8FA0, 0xFF6F9C, 0xE07BE0, 0xA88BFF]),
        Kind(0x2B56C4, 0x7FAEFF, 0xF7FAFF, highlight: 0xD2E2FF, text: 0x1A3F96, glow: 0x5C93FF, shine: 0xBDD4FF, lights: [0x9BE8FF, 0x6FB8FF, 0x5C8CFF, 0x7C78FF, 0xB48CFF]),
        Kind(0xB8741A, 0xFFCF6B, 0xFFFDF2, highlight: 0xFFEBC2, text: 0x7A4A00, glow: 0xFFB938, shine: 0xFFE3A1, lights: [0xFFE98A, 0xFFC94F, 0xFFA04A, 0xFF7F6B, 0xE58BC0])
    ]
    private var kind: Kind { Self.kinds[number % Self.count] }

    var look: Solid.Look { kind.look }
    public var highlight: RGB { kind.highlight }
    public var text: RGB { kind.text }
    public var glow: RGB { kind.glow }
    public var shine: RGB { kind.shine }
    public var lights: [RGB] { kind.lights }

    /// Turning slowly, for the sky of the routine page. Drawn 160 wide.
    public func inSky(at time: Double) -> [Mark] {
        let spot = Spot(80, 80 + sin(time * 0.9) * 4)
        var marks: [Mark] = [.light(RGB(0xFFF6DF), at: spot, radius: 78 + sin(time * 1.8) * 3, opacity: 0.9, adds: false)]
        for index in 0..<12 {
            marks.append(.ray(at: spot, angle: Double(index) * turn / 12 + time * 0.13, length: (index % 2 == 0 ? 56 : 42) + sin(time * 2 + Double(index) * 1.7) * 4, width: 4, opacity: 0.8))
        }
        marks += Solid.gem.marks(at: spot, size: 28, turned: time * 0.7, leaning: 0.2, tilted: 0.04, look, edge: 0.7)
        let shine = time.truncatingRemainder(dividingBy: 2.6)
        if shine < 0.9 { marks.append(.star(.white, at: Spot(spot.x - 8, spot.y - 15), radius: 10 * sin(shine / 0.9 * .pi), turn: 0, bend: 0.16, opacity: 1)) }
        return marks
    }

    /// For a round picture 44 wide.
    public var small: [Mark] { CometScene.body(.dawnCrystal, at: Spot(22, 22), size: 0.21, time: 1.2, crystal: self) }

    /// The small crystals around one that is growing, pointing away from it. The newest may still be opening.
    func around(_ spot: Spot, _ rays: Int, time: Double) -> [Mark] {
        (0..<min(rays, Journey.raysForSun)).flatMap { index -> [Mark] in
            let angle = -Double.pi / 2 + Double(index) * turn / Double(Journey.raysForSun), away = 112.0
            return Solid.gem.marks(at: Spot(spot.x + cos(angle) * away, spot.y + sin(angle) * away), size: index % 2 == 0 ? 25 : 20, turned: time * 0.9 + Double(index), leaning: 0.2,
                                   tilted: angle + .pi / 2, look, edge: 0.6)
        }
    }
}
