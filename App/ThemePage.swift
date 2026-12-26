import SwiftUI
import DawnlineCore

/// Lets someone choose the theme of the whole app. In a small picture each one shows how it moves, again and again.
struct ThemePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Where the pictures are on the screen. The drop starts there.
    @State private var spots: [Look: CGPoint] = [:]
    @State private var toneSpots: [InkTone: CGPoint] = [:]

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize, look = model.data.look
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        ScrollView {
            VStack(spacing: 20) {
                layout { ForEach(Look.allCases, id: \.self) { choice($0) } }
                Text(isLarge && look == .dawn ? "Your text is very large, so the pages look like Horizon. They have to scroll." : "The whole app changes at once, and so do its animations.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.soft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                // The lines have no glass. They come in two colours instead.
                if look == .dawn { atNight }
                if look == .ink || model.data.linesAtNight && look == .dawn { tones.padding(.top, 6) }
                if model.look != .ink { GlassChoice().padding(.top, 6) }
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle("Theme")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: look)
    }

    private func choice(_ look: Look) -> some View {
        let on = look == model.data.look
        return Button { choose(look) } label: {
            ThemeCard(look: look, isOn: on)
        }
        .buttonStyle(.press(0.97))
        .onGeometryChange(for: CGPoint.self) { geo in
            let frame = geo.frame(in: .global)
            return CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.36)
        } action: { spots[look] = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(look.title)
        .accessibilityHint(look.detail)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("look \(look.rawValue)")
    }

    private func choose(_ look: Look) {
        guard look != model.data.look else { return }
        guard !reduceMotion, !TestSupport.isCalm, let spot = spots[look] else { return withAnimation(.smooth(duration: 0.3)) { model.change { $0.look = look } } }
        ThemeDrop.spread(from: spot, line: look == .ink ? model.data.inkTone.shine : nil) { model.change { $0.look = look } }
    }

    private var atNight: some View {
        Toggle(isOn: Binding(get: { model.data.linesAtNight }, set: { new in turn(new) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Lines at night").font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text("Original by day, Lines once the sun has set").font(.subheadline).foregroundStyle(Palette.soft)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .onCard(Palette.tile)
        .accessibilityIdentifier("linesAtNight")
        .linesSwitches()
    }

    /// At night it can be seen at once, and spreads from the picture of the theme that comes.
    private func turn(_ isOn: Bool) {
        let look: Look = isOn ? .ink : .dawn
        guard model.isDark, !model.isRunning, !reduceMotion, !TestSupport.isCalm, let spot = spots[look] else { return withAnimation(.smooth(duration: 0.3)) { model.change { $0.linesAtNight = isOn } } }
        ThemeDrop.spread(from: spot, line: isOn ? model.data.inkTone.shine : nil) { model.change { $0.linesAtNight = isOn } }
    }

    private var tones: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Colour").sectionTitle().padding(.leading, 16)
            HStack(spacing: 10) {
                ForEach(InkTone.allCases, id: \.self) { tone in
                    let on = tone == model.data.inkTone
                    Button { choose(tone) } label: {
                        VStack(spacing: 11) {
                            ToneSign(tone: tone).padding(5).overlay { Circle().strokeBorder(Palette.tick, lineWidth: 2).opacity(on ? 1 : 0) }
                            Text(tone.title).font(.callout.weight(.semibold)).foregroundStyle(on ? Palette.ink : Palette.soft)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .onCard()
                        .contentShape(.rect)
                    }
                    .buttonStyle(.press(0.97))
                    .onGeometryChange(for: CGPoint.self) { geo in
                        let frame = geo.frame(in: .global)
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: { toneSpots[tone] = $0 }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tone.title)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("tone \(tone.rawValue)")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: model.data.inkTone)
    }

    private func choose(_ tone: InkTone) {
        guard tone != model.data.inkTone else { return }
        guard !reduceMotion, !TestSupport.isCalm, let spot = toneSpots[tone] else { return withAnimation(.smooth(duration: 0.3)) { model.change { $0.inkTone = tone } } }
        ThemeDrop.spread(from: spot, line: tone.shine) { model.change { $0.inkTone = tone } }
    }
}

extension Look {
    var title: LocalizedStringKey {
        switch self {
        case .dawn: "Original"
        case .classic: "Horizon"
        case .ink: "Lines"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .dawn: "Night turns into day"
        case .classic: "The sun crosses the sky"
        case .ink: "Your time rises in lines"
        }
    }
}

extension InkTone {
    var title: LocalizedStringKey { self == .gold ? "Gold" : "White" }
    /// The colour of its lines.
    var shine: UIColor { UIColor(hex: self == .gold ? 0xEBCB8F : 0xFFFFFF) }
}

/// A round window onto the lines in one colour. It is dark itself, so that white can be seen on a light page as well.
private struct ToneSign: View {
    let tone: InkTone

    var body: some View {
        let colours = Colours.ink(tone)
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(colours.page))
            for row in 0..<4 {
                let y = size.height * (0.36 + 0.17 * Double(row))
                context.stroke(Path { path in
                    for x in stride(from: 0.0, through: Double(size.width), by: 1) {
                        let point = CGPoint(x: x, y: y + 2.2 * sin(x / 7 + Double(row) * 0.9))
                        if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }, with: .color(colours.tick), lineWidth: 2.2 - 0.3 * Double(row))
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(.circle)
        .overlay { Circle().strokeBorder(colours.tick.opacity(0.35), lineWidth: 1) }
        .accessibilityHidden(true)
    }
}

private struct ThemeCard: View {
    @Environment(\.corners) private var corners
    let look: Look
    let isOn: Bool

    var body: some View {
        let shape = CornerShape(corners.card())
        VStack(spacing: 12) {
            ThemePicture(look: look)
            VStack(spacing: 3) {
                HStack(spacing: 5) {
                    Text(look.title).font(.callout.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.7)
                    if isOn { Image(systemName: "checkmark.circle.fill").font(.callout).symbolRenderingMode(.palette).foregroundStyle(Palette.onTick, Palette.tick).transition(.scale.combined(with: .opacity)) }
                }
                // Two lines on each card, so that all of them are equally high.
                Text(look.detail).font(.footnote).foregroundStyle(Palette.soft).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .padding(.vertical, 15)
        .background(Palette.tile, in: shape)
        .overlay { shape.strokeBorder(isOn ? Palette.tick : Palette.hairline, lineWidth: isOn ? 2.5 : Appearance.shared.isInk ? 1 : 0) }
        .contentShape(.rect)
    }
}

/// A small phone with a running task in one theme. It goes round by itself.
struct ThemePicture: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let look: Look

    private static let width = 98.0, height = 204.0
    /// Where each of them is when nothing moves, and how far they are apart when they do.
    private var still: Double { [.dawn: 0.42, .classic: 0.45, .ink: 0.36][look] ?? 0.4 }
    private var offset: Double { [.dawn: 0.12, .classic: 0.4][look] ?? 0 }

    var body: some View {
        let isCalm = reduceMotion || TestSupport.isCalm, shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isCalm)) { time in
            let round = ThemeRound(at: isCalm ? still : time.date.timeIntervalSinceReferenceDate / ThemeRound.length + offset)
            Canvas { context, size in
                let scale = size.width / Self.width
                context.scaleBy(x: scale, y: scale)
                switch look {
                case .dawn: context.paintOriginal(round, width: Self.width, height: Self.height)
                case .classic: context.paintHorizon(round, width: Self.width, height: Self.height)
                case .ink: context.paintInk(round, width: Self.width, height: Self.height)
                }
            }
        }
        .aspectRatio(Self.width / Self.height, contentMode: .fit)
        .frame(maxWidth: Self.width)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Palette.ink.opacity(0.14), lineWidth: 1) }
        .accessibilityHidden(true)
    }
}

@MainActor private extension GraphicsContext {
    func paintBar(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ colour: Color) {
        fill(Path(roundedRect: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height), cornerRadius: height / 2), with: .color(colour))
    }

    func paintClock(_ seconds: Double, at spot: Spot, size: Double, weight: Font.Weight, _ colour: Color) {
        draw(Text(QuickTask.clock(seconds)).font(.system(size: size, weight: weight)).monospacedDigit().foregroundStyle(colour), at: CGPoint(x: spot.x, y: spot.y))
    }

    /// What lies ahead is night, what is done is day.
    func paintOriginal(_ round: ThemeRound, width: Double, height: Double) {
        let arc = DawnArc(width: width), top = height * (0.9 - 0.74 * round.light), page = CGRect(x: 0, y: 0, width: width, height: height)
        fill(Path(page), with: .linearGradient(Gradient(stops: DawnColors.night), startPoint: .zero, endPoint: CGPoint(x: 0, y: height)))
        paintStars(on: page.size, seconds: 0) { x, y in (x + y * 7).truncatingRemainder(dividingBy: 5) < 1.2 ? 0.8 : 0 }
        let sky = arc.side(top: top, isBelow: false, height: height), land = arc.side(top: top, isBelow: true, height: height), x = width * (0.2 + 0.6 * round.light), sun = Spot(x, arc.y(at: x, top: top) - 1)
        var above = self, below = self
        above.clip(to: sky)
        above.fill(sky, with: .radialGradient(Gradient(stops: DawnColors.air(0.9)), center: CGPoint(x: width / 2, y: top + arc.radius), startRadius: arc.radius, endRadius: arc.radius + 74))
        above.paintGlow(0xFFD9A0, at: sun, radius: 44, opacity: 0.8)
        above.paintSun(at: sun, radius: 6)
        fill(land, with: .linearGradient(Gradient(stops: DawnColors.softDay), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + height)))
        paintLine(arc, top: top, sun: x, up: 1, flash: -0.35)
        below.clip(to: land)
        for (side, colour) in [(above, Color(RGB(0xF5F5F7))), (below, Color(RGB(0x1C1C1E)))] {
            side.paintBar(width / 2, 56, 40, 4.6, colour)
            side.paintClock(round.left.light, at: Spot(width / 2, 84), size: 29, weight: .light, colour)
            side.paintBar(width / 2, 178, 70, 17, colour)
        }
    }

    /// The sun crosses the sky, over a page with cards.
    func paintHorizon(_ round: ThemeRound, width: Double, height: Double) {
        let ground = 92.0, horizon = Horizon(width: width), colours = Colours.dawn, x = width * (0.14 + 0.72 * round.sun)
        func edge(_ x: Double) -> Double { ground + horizon.y(at: x) - Horizon.top }
        fill(Path(CGRect(x: 0, y: 0, width: width, height: height)), with: .linearGradient(Gradient(colors: Sky.Phase.morning.colors), startPoint: .zero, endPoint: CGPoint(x: 0, y: 118)))
        var light = self
        light.opacity = round.sunlight
        let sun = Spot(x, edge(x) - 25 * sin(.pi * (0.06 + 0.88 * round.sun)))
        light.paintGlow(0xFFE2B0, at: sun, radius: 40, opacity: 0.85)
        light.paintSun(at: sun, radius: 9.5)
        paintBar(width / 2, 30, 54, 5.4, colours.ink)
        paintBar(width / 2, 41, 36, 3.6, colours.ink.opacity(0.5))
        fill(Path { path in
            path.move(to: CGPoint(x: 0, y: height))
            for x in stride(from: 0, through: width, by: 2) { path.addLine(to: CGPoint(x: x, y: edge(x))) }
            path.addLine(to: CGPoint(x: width, y: height))
            path.closeSubpath()
        }, with: .color(colours.ground))
        light.stroke(Path { path in
            for place in stride(from: 0, through: x, by: 1.5) {
                let point = CGPoint(x: place, y: edge(place) - 1.7 * min(1, (x - place) / 14) * sin(place / 2.5 - round.sun * 32))
                if place == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }, with: .color(colours.line), style: StrokeStyle(lineWidth: 1.9, lineCap: .round))
        paintBar(width / 2, 119, 78, 17, colours.ink)
        for (index, y) in [143.0, 164, 185].enumerated() {
            fill(Path(roundedRect: CGRect(x: 9, y: y - 8.5, width: 80, height: 17), cornerRadius: 7), with: .color(colours.quiet))
            fill(Path(ellipseIn: CGRect(x: 14.4, y: y - 4.6, width: 9.2, height: 9.2)), with: .color(colours.line.opacity(0.6)))
            let long = 30 - 4 * Double(index)
            paintBar(28 + long / 2, y, long, 3.6, colours.ink.opacity(0.7))
        }
    }

    /// The lines rise, fill the page and sink again.
    func paintInk(_ round: ThemeRound, width: Double, height: Double) {
        let colours = Colours.ink(Appearance.shared.tone), size = CGSize(width: width, height: height), middle = CGPoint(x: width / 2, y: 82)
        fill(Path(CGRect(origin: .zero, size: size)), with: .color(colours.page))
        paintLines(round.ink, on: size, colour: colours.tick, every: 3, width: 0.55)
        // The lines step back behind the clock.
        fill(Path(CGRect(x: 0, y: 36, width: width, height: 92)), with: .radialGradient(Gradient(colors: [colours.page.opacity(0.95), colours.page.opacity(0.8), colours.page.opacity(0)]), center: middle, startRadius: 0, endRadius: 46))
        paintBar(width / 2, 56, 36, 4.6, colours.ink)
        if round.isFull {
            stroke(InkTick().path(in: CGRect(x: width / 2 - 16, y: 73, width: 32, height: 26)).trimmedPath(from: 0, to: round.tick), with: .color(colours.ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
        } else {
            paintClock(round.left.ink, at: Spot(width / 2, 85), size: 34, weight: .thin, colours.ink)
        }
        paintBar(width / 2, 178, 70, 17, colours.tick)
    }
}

/// A tick in one line, the way a pen draws it.
struct InkTick: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.56))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.34, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
    }
}
