import DawnlineCore
import SwiftUI

/// Only for the experiment.
enum TryOut { static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) } }

struct ClockCard: View {
    @Environment(\.corners) private var corners
    let flight: Trash.Flight
    let start: CGRect
    let bin: CGRect
    @State private var since = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: false)) { time in
            let part = CGFloat(min(1, max(0, time.date.timeIntervalSince(since) / 0.93)))
            HStack(spacing: 14) { Badge(symbol: flight.symbol, fill: flight.tint.fill, ink: flight.tint.ink) }
                .frame(width: start.width + (60 - start.width) * min(1, part * 3), height: 60, alignment: .leading)
                .background(Palette.card(Palette.tile, on: flight.start.ground))
                .clipShape(CornerShape(corners.card()))
                .environment(\.colorScheme, flight.start.scheme)
                .scaleEffect(1 - 0.8 * part)
                .position(x: start.midX + (bin.midX - start.midX) * part, y: start.midY + (bin.midY - start.midY) * part)
        }
    }
}
