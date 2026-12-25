import DawnlineCore
import SwiftUI

/// A drop that spreads over the whole screen when someone chooses a theme. In front of it is the look of before, behind it the new one.
@MainActor enum ThemeDrop {
    private static let time = 0.95, steps = 48

    /// `change` switches the look. That happens at once, below a picture of the old one, and the drop then washes the picture away.
    static func spread(from spot: CGPoint, isInk: Bool, change: () -> Void) {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first, let old = window.snapshotView(afterScreenUpdates: false) else { return change() }
        window.addSubview(old)
        change()
        let bounds = window.bounds, drop = InkDrop(spot: Spot(Double(spot.x), Double(spot.y)), width: Double(bounds.width), height: Double(bounds.height))
        let edges = (0...steps).map { step in path(drop.edge(at: InkMotion.ease(Double(step) / Double(steps)))) }
        let hole = CAShapeLayer(), line = CAShapeLayer()
        hole.fillRule = .evenOdd
        old.layer.mask = hole
        line.fillColor = nil
        line.strokeColor = (isInk ? window.traitCollection.userInterfaceStyle == .dark ? UIColor.white : .black : .clear).cgColor
        line.lineWidth = 2
        window.layer.addSublayer(line)
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            old.removeFromSuperview()
            line.removeFromSuperlayer()
        }
        run(edges.map { around($0, bounds) }, on: hole)
        run(edges, on: line)
        CATransaction.commit()
    }

    /// Each shape has as many points as the one before it, so one flows into the next.
    private static func run(_ shapes: [CGPath], on layer: CAShapeLayer) {
        let animation = CAKeyframeAnimation(keyPath: "path")
        animation.values = shapes
        animation.duration = time
        layer.path = shapes.last
        layer.add(animation, forKey: "drop")
    }

    private static func path(_ points: [Spot]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points.map { CGPoint(x: $0.x, y: $0.y) })
        path.closeSubpath()
        return path
    }

    /// The whole screen with a hole in it.
    private static func around(_ edge: CGPath, _ bounds: CGRect) -> CGPath {
        let path = CGMutablePath()
        path.addRect(bounds)
        path.addPath(edge)
        return path
    }
}
