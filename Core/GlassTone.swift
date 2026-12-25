import Foundation

/// How clear or how dark the glass of the app is, as on the slider in Settings.
public struct GlassTone: Equatable, Sendable {
    /// -1 is as clear as glass gets, 0 is how the iPhone shows it, and 1 is dark.
    public let level: Double
    public static let neutral = GlassTone(0)

    public init(_ level: Double) {
        let level = level.isFinite ? min(1, max(-1, level)) : 0
        // Close to the middle it settles there.
        self.level = abs(level) < 0.06 ? 0 : level
    }

    public var isNeutral: Bool { level == 0 }
    public var isClear: Bool { level < 0 }
    /// So dark that what is on it has to be light, also by day.
    public var isDark: Bool { level >= 0.35 }

    /// How much colour lies in the glass: that of the page in clear glass, which has less of it the clearer it gets, and black in dark glass.
    /// It skips the greys in the middle, on which neither dark nor light symbols can be read well.
    public var shade: Double {
        if isNeutral { return 0 }
        if isClear { return 0.3 * (1 + level) }
        return isDark ? 0.6 + 0.14 * (level - 0.35) / 0.65 : 0.22 * level / 0.35
    }

    /// For VoiceOver: how far it is from the middle.
    public var percent: Int { Int((abs(level) * 100).rounded()) }
}
