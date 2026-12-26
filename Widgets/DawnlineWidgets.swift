import ActivityKit
import DawnlineCore
import SwiftUI
import WidgetKit

@main
struct DawnlineWidgets: WidgetBundle {
    var body: some Widget { IslandWidget() }
}

/// What runs in Dawnline, in the Dynamic Island and on the Lock Screen.
struct IslandWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: IslandActivity.self) { context in
            let face = IslandFace(context.state, isOutdated: context.isStale)
            LockCard(face: face)
                .activityBackgroundTint(face.ink != nil ? .black.opacity(0.78) : Night.card)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(face.link)
        } dynamicIsland: { context in
            let face = IslandFace(context.state, isOutdated: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { IslandBadge(face: face, size: 46).padding(.leading, 4) }
                DynamicIslandExpandedRegion(.trailing) { IslandClock(clock: face.clock, size: 34, inkTone: face.ink).padding(.trailing, 4) }
                DynamicIslandExpandedRegion(.center) { IslandWords(face: face, alignment: .center) }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 12) {
                        IslandSteps(face: face)
                        IslandButtons(face: face)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: face.symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(Night.ink(face.isWater, face.ink)).padding(.leading, 2)
            } compactTrailing: {
                IslandClock(clock: face.clock, size: 15, weight: .semibold, ink: Night.ink(face.isWater, face.ink), isSmall: true)
            } minimal: {
                IslandRing(face: face)
            }
            .widgetURL(face.link)
            .keylineTint(Night.light(face.isWater, face.ink))
        }
    }
}

extension IslandFace {
    var link: URL? { URL(string: "dawnline://\(place)") }
}

/// The colours of the app at night. The Dynamic Island is always black, and the card on the Lock Screen is dark on every wallpaper.
enum Night {
    static let card = Color(red: 0.055, green: 0.071, blue: 0.157).opacity(0.72)
    static let soft = Color.white.opacity(0.66)
    static let quiet = Color.white.opacity(0.16)
    static let gold = Color(red: 0.922, green: 0.796, blue: 0.561)
    /// The lines have only one colour, white or gold.
    static func ink(_ isWater: Bool, _ tone: InkTone?) -> Color { tone != nil ? (tone == .gold ? gold : .white) : isWater ? Color(red: 0.612, green: 0.784, blue: 1) : Color(red: 1, green: 0.745, blue: 0.541) }
    static func fill(_ isWater: Bool, _ tone: InkTone?) -> Color { tone != nil ? quiet : isWater ? Color(red: 0.106, green: 0.208, blue: 0.341) : Color(red: 0.329, green: 0.196, blue: 0.102) }
    static func light(_ isWater: Bool, _ tone: InkTone?) -> Color { tone != nil ? (tone == .gold ? gold : .white) : isWater ? Color(red: 0.40, green: 0.66, blue: 1) : Color(red: 1, green: 0.624, blue: 0.302) }
}
