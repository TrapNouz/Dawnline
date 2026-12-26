import SwiftUI
import DawnlineCore

/// The title of a page. In Ink the small line stands above it, and the title is large and tight.
struct PageTitle: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: LocalizedStringKey
    let note: Text
    /// On the blue sky of the day, grey could not be read.
    var isOnDay = false

    var body: some View {
        let isInk = Appearance.shared.isInk
        VStack(alignment: .leading, spacing: isInk ? 4 : 2) {
            if isInk { note.font(.subheadline.weight(.medium)).foregroundStyle(Palette.soft) }
            Text(title)
                .font(isInk ? .system(size: typeSize.isAccessibilitySize ? 52 : 42, weight: .semibold) : .largeTitle.weight(.bold))
                .tracking(isInk ? -1.2 : 0)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if !isInk { note.font(.body).foregroundStyle(isOnDay ? Palette.ink.opacity(0.85) : Palette.soft) }
        }
    }
}

/// The name of something that gets done. In Ink a pen goes through it, over all of its lines at once.
struct PennedName: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let name: String
    let isDone: Bool

    var body: some View {
        let isInk = Appearance.shared.isInk
        Text(name)
            .foregroundStyle(isInk && isDone ? Palette.quietInk : Palette.ink)
            .overlay {
                if isInk {
                    Text(name).strikethrough(true, color: Palette.tick).foregroundStyle(.clear)
                        .mask(alignment: .leading) { Rectangle().scaleEffect(x: isDone ? 1 : 0, anchor: .leading) }
                        .accessibilityHidden(true)
                }
            }
            .animation(reduceMotion || TestSupport.isCalm ? nil : .easeInOut(duration: 0.26), value: isDone)
    }
}

/// The comet of Ink: a dot with a tail of fine lines. It flies in, and then it stays where it is and breathes. Every stage gives it more lines.
struct InkComet: View {
    let stage: Stage
    let isCalm: Bool
    @State private var since = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isCalm)) { time in
            let seconds = isCalm ? 60 : time.date.timeIntervalSince(since)
            Canvas { context, size in paint(seconds, in: context, size) }
        }
        .accessibilityHidden(true)
    }

    private var lines: Int { [.stardust: 2, .meteor: 3, .comet: 4, .brightComet: 5, .starShard: 6, .crystal: 7, .dawnCrystal: 8][stage] ?? 4 }

    private func paint(_ seconds: Double, in context: GraphicsContext, _ size: CGSize) {
        let width = Double(size.width), height = Double(size.height), scale = width / 440, ink = Palette.tick
        let part = min(1, max(0, (seconds - 0.1) / 1.5)), way = 1 - pow(1 - part, 5), calm = isCalm ? 0 : seconds
        for star in 0..<18 {
            let x = (Double(star * 97 + 41).truncatingRemainder(dividingBy: 400) + 20) * scale, y = (0.16 + 0.8 * (Double(star * 61 % 97) / 97)) * height, size = (0.9 + Double(star % 3) * 0.35) * scale
            context.fill(Path(ellipseIn: CGRect(x: x - size, y: y - size, width: size * 2, height: size * 2)), with: .color(ink.opacity(0.18 + 0.3 * (0.5 + 0.5 * sin(calm * 1.7 + Double(star) * 2.1)))))
        }
        let head = CGPoint(x: (-70 + (300 + 70) * way) * scale, y: height * (1.5 - 0.95 * way) + 4 * sin(calm * 1.5) * scale), angle = 0.72, back = CGPoint(x: -cos(angle), y: sin(angle))
        let bold = 15.0 + 0.6 * Double(lines)
        for line in -lines...lines {
            let place = Double(line), long = (150 + 16 * Double(lines) - abs(place) * 20 + 14 * sin(place * 5.3)) * (1.7 - 0.7 * way), off = place * 2.6 * 6 / Double(lines + 1)
            let path = Path { path in
                for step in stride(from: 14.0, through: max(20, long), by: 4) {
                    let share = step / long, spread = off * (1 + 1.5 * share) + 3.2 * share * sin(step * 0.03 - calm * 3.2 + place * 0.5)
                    let point = CGPoint(x: head.x + (back.x * step - back.y * spread) * scale, y: head.y + (back.y * step + back.x * spread) * scale)
                    if step == 14 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            let end = CGPoint(x: head.x + back.x * long * scale, y: head.y + back.y * long * scale)
            context.stroke(path, with: .linearGradient(Gradient(stops: [.init(color: ink.opacity(0.95), location: 0), .init(color: ink.opacity(0.5), location: 0.35), .init(color: ink.opacity(0), location: 1)]), startPoint: head, endPoint: end), style: StrokeStyle(lineWidth: 1.25 * scale, lineCap: .round))
        }
        context.fill(Path(ellipseIn: CGRect(x: head.x - bold * scale, y: head.y - bold * scale, width: bold * 2 * scale, height: bold * 2 * scale)), with: .color(ink))
        let ring = (bold + 8 + 1.5 * sin(calm * 2.2)) * scale
        context.stroke(Path(ellipseIn: CGRect(x: head.x - ring, y: head.y - ring, width: ring * 2, height: ring * 2)), with: .color(ink.opacity(0.4)), lineWidth: 0.8 * scale)
    }
}

/// The settings lists of iOS, in the theme that is on. In Ink they have its page and its cards.
struct PlainForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View { Form { Group { content }.modifier(PlainRows()) }.modifier(PlainPage()) }
}

/// The same for a list whose rows can be moved or swiped away.
struct PlainList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View { List { Group { content }.modifier(PlainRows()) }.modifier(PlainPage()) }
}

private struct PlainRows: ViewModifier {
    func body(content: Content) -> some View { if Appearance.shared.isInk { content.listRowBackground(Palette.tile).listRowSeparatorTint(Palette.hairline) } else { content } }
}

private struct PlainPage: ViewModifier {
    func body(content: Content) -> some View { if Appearance.shared.isInk { content.scrollContentBackground(.hidden).background(Palette.page.ignoresSafeArea()) } else { content } }
}
