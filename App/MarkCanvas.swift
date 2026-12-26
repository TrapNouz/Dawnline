import SwiftUI
import DawnlineCore

/// Paints the shapes of a drawing that is `width` wide, as large as there is room.
struct MarkCanvas: View {
    let marks: [Mark]
    let width: Double
    /// The sky of this stage is painted first. Light that adds can only make brighter what is in the same drawing.
    var sky: Stage?
    /// By day it is another one: from the top to the bottom.
    var day: [Color]?

    var body: some View {
        Canvas(opaque: sky != nil) { context, size in
            if let sky {
                let colours = Gradient(colors: day ?? [Color(sky.skyTop), Color(sky.skyBottom)])
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(colours, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            }
            context.scaleBy(x: size.width / width, y: size.width / width)
            context.paint(marks)
        }
    }
}

extension Color {
    init(_ colour: RGB) { self.init(.sRGB, red: colour.red, green: colour.green, blue: colour.blue) }
}

extension CGPoint {
    init(_ spot: Spot) { self.init(x: spot.x, y: spot.y) }
}

@MainActor private enum SoftLight {
    /// Drawn once. Hundreds of them are painted for every picture, and a picture is quicker than a gradient.
    static let image: Image = {
        let size = CGSize(width: 128, height: 128), middle = CGPoint(x: 64, y: 64)
        let picture = UIGraphicsImageRenderer(size: size).image { context in
            let stops: [(CGFloat, CGFloat)] = [(0, 1), (0.25, 0.55), (0.6, 0.13), (1, 0)]
            let colours = stops.map { UIColor(white: 1, alpha: $0.1).cgColor } as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colours, locations: stops.map(\.0)) else { return }
            context.cgContext.drawRadialGradient(gradient, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: 64, options: [])
        }
        return Image(uiImage: picture).renderingMode(.template)
    }()
}

extension GraphicsContext {
    @MainActor func paint(_ marks: [Mark]) {
        var lights: [RGB: ResolvedImage] = [:]
        for mark in marks {
            switch mark {
            case .light(let colour, let spot, let radius, let opacity, let adds):
                guard radius > 0, opacity > 0 else { continue }
                if lights[colour] == nil {
                    lights[colour] = resolve(SoftLight.image)
                    lights[colour]?.shading = .color(Color(colour))
                }
                guard let light = lights[colour] else { continue }
                var layer = self
                layer.opacity = min(1, opacity)
                if adds { layer.blendMode = .plusLighter }
                layer.draw(light, in: CGRect(x: spot.x - radius, y: spot.y - radius, width: radius * 2, height: radius * 2))
            case .disc(let colour, let spot, let radius, let opacity):
                fill(Path(ellipseIn: CGRect(x: spot.x - radius, y: spot.y - radius, width: radius * 2, height: radius * 2)), with: .color(Color(colour).opacity(opacity)))
            case .shape(let corners, let colour, let opacity, let edge, let width):
                var path = Path()
                path.addLines(corners.map { CGPoint($0) })
                path.closeSubpath()
                let shading = Shading.color(Color(colour).opacity(opacity))
                fill(path, with: shading)
                // Without it, a hair of what is behind shows between two sides.
                stroke(path, with: shading, style: StrokeStyle(lineWidth: 0.6, lineJoin: .round))
                if edge > 0 { stroke(path, with: .color(.white.opacity(edge)), style: StrokeStyle(lineWidth: width, lineJoin: .round)) }
            case .star(let colour, let spot, let radius, let turn, let bend, let opacity):
                func point(_ quarters: Double, _ length: Double) -> CGPoint {
                    let angle = turn + quarters * .pi / 2
                    return CGPoint(x: spot.x + cos(angle) * length, y: spot.y + sin(angle) * length)
                }
                var path = Path()
                path.move(to: point(0, radius))
                for quarter in 0..<4 { path.addQuadCurve(to: point(Double(quarter) + 1, radius), control: point(Double(quarter) + 0.5, radius * bend)) }
                fill(path, with: .color(Color(colour).opacity(opacity)))
            case .line(let colour, let from, let to, let width, let opacity):
                var path = Path()
                path.move(to: CGPoint(from))
                path.addLine(to: CGPoint(to))
                stroke(path, with: .color(Color(colour).opacity(opacity)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            case .ring(let colour, let spot, let across, let up, let width, let opacity):
                stroke(Path(ellipseIn: CGRect(x: spot.x - across, y: spot.y - up, width: across * 2, height: up * 2)), with: .color(Color(colour).opacity(opacity)), lineWidth: width)
            case .ray(let spot, let angle, let length, let width, let opacity):
                let tip = CGPoint(x: spot.x + sin(angle) * length, y: spot.y - cos(angle) * length)
                var path = Path()
                path.move(to: CGPoint(x: spot.x - cos(angle) * width / 2, y: spot.y - sin(angle) * width / 2))
                path.addLine(to: tip)
                path.addLine(to: CGPoint(x: spot.x + cos(angle) * width / 2, y: spot.y + sin(angle) * width / 2))
                path.closeSubpath()
                fill(path, with: .linearGradient(Gradient(colors: [.white.opacity(opacity), .white.opacity(0)]), startPoint: CGPoint(spot), endPoint: tip))
            }
        }
    }
}
