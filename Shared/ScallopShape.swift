import SwiftUI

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
