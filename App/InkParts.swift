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

extension View {
    /// Switches in here look like those of the theme that is on.
    @ViewBuilder func linesSwitches() -> some View { if Appearance.shared.isInk { toggleStyle(LinesSwitch()) } else { self } }
}

/// A switch for Lines. The one of iOS has a white knob, which could not be seen on white.
struct LinesSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Capsule().fill(on ? Palette.tick : Palette.quiet)
                    .overlay { Capsule().strokeBorder(Palette.ink.opacity(on ? 0 : 0.28), lineWidth: 1) }
                    .overlay(alignment: on ? .trailing : .leading) { Circle().fill(on ? Palette.onTick : Palette.soft).padding(4) }
                    .frame(width: 52, height: 30)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.3, bounce: 0.25), value: on)
        .sensoryFeedback(.selection, trigger: on)
        // For VoiceOver it stays the switch that everybody knows.
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// A stage of the comet as a small sign: a dot whose tail gets longer and wider, and a crystal at the end.
struct InkStage: View {
    let stage: Stage

    var body: some View {
        let place = Double(Stage.allCases.firstIndex(of: stage) ?? 0)
        Canvas { context, size in
            let colour = GraphicsContext.Shading.color(Palette.tick), line = StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
            if place >= 5 {
                // Cut like a gem, and the last one shines.
                let box = CGRect(x: size.width * 0.33, y: size.height * 0.24, width: size.width * 0.34, height: size.height * 0.52), high = box.minY + box.height * 0.32
                context.stroke(Path { path in
                    path.addLines([CGPoint(x: box.midX, y: box.minY), CGPoint(x: box.maxX, y: high), CGPoint(x: box.midX, y: box.maxY), CGPoint(x: box.minX, y: high)])
                    path.closeSubpath()
                    path.addLines([CGPoint(x: box.minX, y: high), CGPoint(x: box.maxX, y: high)])
                }, with: colour, style: line)
                if place > 5 {
                    for step in 0..<8 where step % 4 != 2 {
                        let angle = Double(step) / 8 * 2 * .pi, middle = CGPoint(x: size.width / 2, y: size.height / 2), from = size.width * 0.35, to = size.width * 0.43
                        context.stroke(Path { path in
                            path.move(to: CGPoint(x: middle.x + cos(angle) * from, y: middle.y + sin(angle) * from))
                            path.addLine(to: CGPoint(x: middle.x + cos(angle) * to, y: middle.y + sin(angle) * to))
                        }, with: colour, style: line)
                    }
                }
            } else {
                let bold = size.width * (0.075 + 0.014 * place), head = CGPoint(x: size.width * (0.5 + 0.035 * place), y: size.height * (0.5 - 0.035 * place)), count = Int(place)
                context.fill(Path(ellipseIn: CGRect(x: head.x - bold, y: head.y - bold, width: bold * 2, height: bold * 2)), with: colour)
                for number in 0..<count {
                    // Side by side, down to the left. The middle one is the longest.
                    let side = (Double(number) - Double(count - 1) / 2) * size.width * 0.075, long = size.width * (0.2 + 0.045 * place) - abs(side) * 0.8, start = bold + 2.5
                    context.stroke(Path { path in
                        path.move(to: CGPoint(x: head.x - 0.707 * (start + side), y: head.y + 0.707 * (start - side)))
                        path.addLine(to: CGPoint(x: head.x - 0.707 * (start + long + side), y: head.y + 0.707 * (start + long - side)))
                    }, with: colour, style: line)
                }
            }
        }
        .frame(width: 38, height: 38)
        .background(Palette.quiet, in: .circle)
        .accessibilityHidden(true)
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
    func body(content: Content) -> some View { if Appearance.shared.isInk { content.scrollContentBackground(.hidden).background(Palette.page.ignoresSafeArea()).toggleStyle(LinesSwitch()) } else { content } }
}
