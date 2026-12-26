import DawnlineCore
import SwiftUI

/// The theme that is on. Every colour asks here, so a page changes with it wherever it uses one.
@Observable final class Appearance: @unchecked Sendable {
    static let shared = Appearance()

    /// Only changed on the main thread, by `show`.
    private(set) var look = Look.dawn
    private(set) var tone = InkTone.white

    var isInk: Bool { look == .ink }

    @MainActor func show(_ new: Look, _ newTone: InkTone) {
        if new != look { look = new }
        if newTone != tone { tone = newTone }
    }
}

/// All colours of one theme, each for a light and a dark iPhone.
struct Colours: Sendable {
    let ink, onInk, soft, quietInk: Color
    let ground, page, tile, quiet, card, sheet: Color
    let tone, toneInk, add, addInk, line, tick, onTick, danger: Color
    let water, waterEmpty, skyTop, dawnTop: Color
    /// How strong the line between two rows is.
    let hairline: Double

    static let dawn = Colours(
        ink: Palette.dynamic(0x1C1C1E, 0xF5F5F7), onInk: Palette.dynamic(0xFFFFFF, 0x1C1C1E), soft: Palette.dynamic(0x55555B, 0xB4B4BC), quietInk: Palette.dynamic(0x6E6E75, 0xA2A2AA),
        ground: Palette.dynamic(0xFFFFFF, 0x121214), page: Palette.dynamic(0xF2F2F7, 0x0B0B0D), tile: Palette.dynamic(0xFFFFFF, 0x1D1D20), quiet: Palette.dynamic(0xF0F0F4, 0x2A2A2E),
        card: Palette.dynamic(0xF6F6F8, 0x202024), sheet: Palette.dynamic(0xFFFFFF, 0x2A2A2E),
        tone: Palette.dynamic(0xFFE3CB, 0x54321A), toneInk: Palette.dynamic(0x5A2700, 0xFFDCC0), add: Palette.dynamic(0xFFB273, 0xFFA45C), addInk: Palette.dynamic(0x3D1A00, 0x3D1A00),
        line: Palette.dynamic(0xFF9238, 0xFF9A45), tick: Palette.dynamic(0xD9660F, 0xE8782A), onTick: .white, danger: Palette.dynamic(0xC4281C, 0xFF968C),
        water: Palette.dynamic(0x1677E8, 0x4C9BFF), waterEmpty: Palette.dynamic(0xD5D8E0, 0x3A3D45), skyTop: Palette.dynamic(0xCFE2FB, 0x1A2A40), dawnTop: Palette.dynamic(0xFFE6CC, 0x3A2616),
        hairline: 0.09)

    /// Always dark, and every colour is a solid one. Only the lines, the buttons and the symbols shine.
    static func ink(_ tone: InkTone) -> Colours { tone == .gold ? gold : white }
    static let white = lines(shine: 0xFFFFFF, words: 0xFFFFFF, soft: 0xB3B3BC, quietInk: 0x9C9CA6, page: 0x07070A, card: 0x101015, raised: 0x15151B, quiet: 0x1E1E26, empty: 0x33333D)
    static let gold = lines(shine: 0xEBCB8F, words: 0xFFF9EE, soft: 0xC6B69B, quietInk: 0xAD9C80, page: 0x0B0806, card: 0x16110C, raised: 0x1C160F, quiet: 0x281F14, empty: 0x43351F)

    private static func lines(shine: UInt32, words: UInt32, soft: UInt32, quietInk: UInt32, page: UInt32, card: UInt32, raised: UInt32, quiet: UInt32, empty: UInt32) -> Colours {
        func solid(_ colour: UInt32) -> Color { Palette.dynamic(colour, colour) }
        return Colours(
            ink: solid(words), onInk: solid(page), soft: solid(soft), quietInk: solid(quietInk),
            ground: solid(page), page: solid(page), tile: solid(card), quiet: solid(quiet), card: solid(card), sheet: solid(raised),
            tone: solid(quiet), toneInk: solid(shine), add: solid(shine), addInk: solid(page), line: solid(shine), tick: solid(shine), onTick: solid(page), danger: solid(0xFF968C),
            water: solid(shine), waterEmpty: solid(empty), skyTop: solid(page), dawnTop: solid(page),
            hairline: 0.12)
    }
}

/// The symbols of Ink are outlines, as thin as its lines.
@MainActor enum InkSymbol {
    private static var known: [String: String] = [:]

    /// The same symbol without its filling. A few exist only filled, and stay as they are.
    static func outline(_ name: String) -> String {
        guard name.contains(".fill") else { return name }
        if let known = known[name] { return known }
        let plain = name.replacingOccurrences(of: ".fill", with: ""), found = UIImage(systemName: plain) == nil ? name : plain
        known[name] = found
        return found
    }

    /// The one that fits the theme that is on.
    static func now(_ name: String) -> String { Appearance.shared.isInk ? outline(name) : name }
}
