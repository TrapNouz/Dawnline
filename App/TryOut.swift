import DawnlineCore
import SwiftUI

/// Only for the experiment.
enum TryOut { static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) } }

/// The row folds up around its icon, swings over the bin and drops in.
struct OldFlyingCard: View {
    @Environment(\.corners) private var corners
    let flight: Trash.Flight
    let start: CGRect
    let bin: CGRect
    @State private var isFlying = false

    private struct Pose {
        var x: CGFloat
        var y: CGFloat
        var width: CGFloat
        var height: CGFloat
        var text = 1.0
        var scale = 1.0
        var angle = 0.0
        var opacity = 1.0
    }

    private var top: CGFloat { min(start.midY - 30, bin.midY - 150) }

    var body: some View {
        KeyframeAnimator(initialValue: Pose(x: start.midX, y: start.midY, width: start.width, height: start.height), trigger: isFlying) { pose in
            HStack(spacing: 14) {
                Badge(symbol: flight.symbol, fill: flight.tint.fill, ink: flight.tint.ink)
                Text(flight.title).font(.body.weight(.medium)).foregroundStyle(Palette.ink).lineLimit(1).fixedSize().opacity(pose.text)
            }
            .padding(.leading, 8 + 6 * pose.text)
            .frame(width: max(1, pose.width), height: max(1, pose.height), alignment: .leading)
            .background(Palette.card(Palette.tile, on: flight.start.ground))
            .clipShape(CornerShape(corners.card()))
            .shadow(color: .black.opacity(0.16), radius: 14, y: 8)
            .environment(\.colorScheme, flight.start.scheme)
            .rotationEffect(.degrees(pose.angle))
            .scaleEffect(pose.scale)
            .opacity(pose.opacity)
            .position(x: pose.x, y: pose.y)
        } keyframes: { _ in
            KeyframeTrack(\.width) { CubicKeyframe(60, duration: 0.32) }
            KeyframeTrack(\.height) { CubicKeyframe(60, duration: 0.32) }
            KeyframeTrack(\.text) { LinearKeyframe(0, duration: 0.2) }
            KeyframeTrack(\.x) {
                LinearKeyframe(start.midX, duration: 0.16)
                CubicKeyframe(bin.midX, duration: 0.56)
            }
            KeyframeTrack(\.y) {
                CubicKeyframe(start.midY - 8, duration: 0.16)
                CubicKeyframe(top, duration: 0.32)
                CubicKeyframe(bin.midY - 40, duration: 0.28)
                CubicKeyframe(bin.midY + 2, duration: 0.17)
            }
            KeyframeTrack(\.scale) {
                CubicKeyframe(1.03, duration: 0.14)
                CubicKeyframe(0.9, duration: 0.34)
                CubicKeyframe(0.46, duration: 0.28)
                CubicKeyframe(0.2, duration: 0.17)
            }
            KeyframeTrack(\.angle) {
                CubicKeyframe(-7, duration: 0.3)
                CubicKeyframe(16, duration: 0.46)
                CubicKeyframe(24, duration: 0.17)
            }
            KeyframeTrack(\.opacity) {
                LinearKeyframe(1, duration: 0.84)
                LinearKeyframe(0, duration: 0.09)
            }
        }
        .onAppear { isFlying = true }
    }
}

