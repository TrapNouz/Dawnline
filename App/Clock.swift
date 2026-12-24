import Darwin
import DawnlineCore
import Foundation

extension ClockReading {
    /// What the phone's clocks say now. Used on this phone only, to see how much time really went by.
    static var now: ClockReading {
        ClockReading(date: .now, uptime: Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000, boot: start)
    }

    /// Stays the same until the phone is switched off.
    private static let start: String? = {
        var length = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &length, nil, 0) == 0, length > 1 else { return nil }
        var text = [UInt8](repeating: 0, count: length)
        guard sysctlbyname("kern.bootsessionuuid", &text, &length, nil, 0) == 0 else { return nil }
        let id = String(decoding: text.prefix { $0 != 0 }, as: UTF8.self)
        return id.isEmpty ? nil : id
    }()
}
