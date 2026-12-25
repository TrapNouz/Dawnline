@testable import DawnlineCore
import Foundation
import Testing

@Suite struct GlassToneTests {
    @Test func itStaysOnTheSlider() {
        #expect(GlassTone(-4).level == -1 && GlassTone(3).level == 1)
        #expect(GlassTone(.nan).level == 0)
        #expect(GlassTone(0.04).isNeutral && GlassTone(-0.05).isNeutral, "close to the middle it settles there")
        #expect(!GlassTone(0.1).isNeutral)
    }

    @Test func theFurtherTheClearerOrDarker() {
        let clear = stride(from: -1.0, through: -0.1, by: 0.1).map { GlassTone($0).shade }
        #expect(clear == clear.sorted() && clear[0] == 0)
        let dark = stride(from: 0.1, through: 1.0, by: 0.1).map { GlassTone($0).shade }
        #expect(dark == dark.sorted() && dark.last! > 0.7 && dark.last! < 0.8, "smoked, but never plain black")
    }

    /// Wherever the slider stands, symbols can be read on the glass. What the glass itself adds only helps.
    @Test func symbolsCanAlwaysBeRead() {
        let dark = RGB(0x1C1C1E), light = RGB(0xF5F5F7), black = RGB(0x000000)
        // White ground, morning, day, evening and the land in the light, then night, the start page of a dark iPhone and its black ground.
        let days: [UInt32] = [0xFFFFFF, 0xA5CBF7, 0x8EC5FF, 0xA3A6DE, 0xFFF7EE, 0xF0E9E0], nights: [UInt32] = [0x0A1029, 0x17335A, 0x121214]
        for step in -20...20 {
            let tone = GlassTone(Double(step) / 20)
            for ground in days.map({ RGB($0) }) {
                let glass = tone.isClear || tone.isNeutral ? ground : ground.mixed(with: black, by: tone.shade)
                #expect(contrast(tone.isDark ? light : dark, glass) >= 4.5, "at \(tone.level) by day")
            }
            for ground in nights.map({ RGB($0) }) {
                let glass = tone.isClear || tone.isNeutral ? ground : ground.mixed(with: black, by: tone.shade)
                #expect(contrast(light, glass) >= 4.5, "at \(tone.level) by night")
            }
        }
    }

    private func contrast(_ a: RGB, _ b: RGB) -> Double {
        func light(_ colour: RGB) -> Double {
            func part(_ value: Double) -> Double { value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
            return 0.2126 * part(colour.red) + 0.7152 * part(colour.green) + 0.0722 * part(colour.blue)
        }
        let values = [light(a), light(b)].sorted()
        return (values[1] + 0.05) / (values[0] + 0.05)
    }

    @Test func itIsKeptAndOldDataHasNone() throws {
        var data = AppData()
        #expect(data.glass == 0)
        data.glass = 0.7
        #expect(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data)).glass == 0.7)
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        old["glass"] = nil
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old)).glass == 0)
    }
}
