import SwiftUI
import DawnlineCore

/// The four tabs, the bin and the plus. Your comet carries the highlight from tab to tab.
struct BottomBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flight = TabFlight()
    @State private var isMoving = false
    /// Counts up whenever something starts to move.
    @State private var starts = 0
    @State private var tabsWidth: CGFloat = 232
    @State private var barWidth: CGFloat = 362
    @State private var gain: Gain?

    private struct Gain: Equatable {
        let id = UUID()
        let text: String
        let isLevel: Bool
    }

    static let margin: CGFloat = 20
    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }
    /// Ink has a dot that hops, and no comet that flies.
    private var isInk: Bool { Appearance.shared.isInk }
    private var stage: Stage { model.data.journey.stage }
    private var crystal: Crystal { model.data.journey.flying }

    private var places: CometJump.Places {
        let count = AppModel.Page.allCases.count, tabs = Double(tabsWidth), bar = Double(barWidth), tab = (tabs - 8) / Double(count)
        return CometJump.Places(tabs: (0..<count).map { 4 + tab * (Double($0) + 0.5) }, tabWidth: tab, bar: 0...tabs, plus: (bar - 62)...bar)
    }

    var body: some View {
        TimelineView(.animation(paused: !isMoving)) { time in
            bar(flight.jump(at: time.date, stage: stage, crystal: crystal, tab: model.page.rawValue, places: places))
        }
        .overlay(alignment: .topLeading) { gainBubble }
        .padding(.horizontal, Self.margin)
        .padding(.bottom, 6)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .onChange(of: model.page) { _, page in
            guard !isCalm, !isInk else { return }
            flight.go(to: page.rawValue)
            move()
        }
        .task(id: starts) {
            while isMoving {
                try? await Task.sleep(for: .milliseconds(200))
                if Task.isCancelled { return }
                if !flight.isMoving { isMoving = false }
            }
        }
        // A shine now and then, for the higher stages.
        .task(id: stage) {
            guard !isCalm, stage >= .brightComet else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(9))
                guard !Task.isCancelled, !isMoving, !isInk else { continue }
                flight.shine()
                move()
            }
        }
        .onChange(of: model.data.journey.xp) { old, new in
            guard new > old else { return }
            let level = Journey.level(at: new), isLevel = level > Journey.level(at: old), now = Stage(level: level)
            let title = now > Stage(level: Journey.level(at: old)) ? "Level \(level): \(now.name)" : "Level \(level)"
            show(Gain(text: isLevel ? title : "+\(new - old) XP", isLevel: isLevel))
            if isLevel { AccessibilityNotification.Announcement("You reached level \(level)").post() }
        }
        .onChange(of: stage) {
            guard !isCalm, !isInk else { return }
            flight.celebrate()
            move()
        }
        .sensoryFeedback(.success, trigger: gain) { _, new in new?.isLevel ?? false }
    }

    private func move() {
        isMoving = true
        starts += 1
    }

    // MARK: The bar

    private func bar(_ jump: CometJump) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                item(.routine, "Routine", jump) { Image(systemName: InkSymbol.now("sun.horizon.fill")) }
                item(.todo, "To-do", jump) { Image(systemName: "checklist") }
                item(.quick, "Quick", jump) { Image(systemName: QuickTask.symbol) }
                item(.journey, "Journey", jump) { CometGlyph().stroke(style: StrokeStyle(lineWidth: isInk ? 1.6 : 2.2, lineCap: .round)).frame(width: 24, height: 21) }
            }
            .background { if !isCalm, !isInk { TabHighlight(jump: jump) } }
            .padding(4)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { tabsWidth = $0 }
            .overlay { if isInk { InkDot(tabs: places.tabs, tab: model.page.rawValue, isCalm: isCalm) } }
            .modifier(BarGround(isInk: isInk))
            .offset(y: jump.barLift)
            // Four tabs, the bin and the plus have to fit on the smallest iPhone.
            .layoutPriority(1)
            Spacer(minLength: 6)
            BinButton()
            Spacer(minLength: 6)
            plus.offset(y: jump.plusLift)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
        .background { if isMoving { BarCanvas(marks: jump.behind) } }
        .overlay {
            if isMoving {
                DawnWave(bands: jump.bands, tabs: tabsWidth, lifts: (jump.barLift, jump.plusLift))
                BarCanvas(marks: jump.front)
            }
        }
    }

    /// What the plus adds on this page.
    private var adds: (sheet: AppModel.Sheet, label: LocalizedStringKey) {
        switch model.page {
        case .todo: (.newTodo(folder: nil), "Add a to-do")
        case .quick: (.newQuick(name: nil), "Add a quick task")
        case .routine, .journey: (.newTask, "Add a task")
        }
    }

    private var plus: some View {
        let adds = adds, shape = CornerShape(corners.square(62))
        return Button { model.sheet = adds.sheet } label: {
            Image(systemName: "plus")
                .font(.system(size: isInk ? 27 : 24, weight: isInk ? .light : .semibold))
                .foregroundStyle(isInk ? Palette.ink : Palette.addInk)
                .frame(width: 62, height: 62)
                .background(isInk ? Palette.page : Palette.add, in: shape)
                .overlay { shape.strokeBorder(Palette.ink, lineWidth: isInk ? 1.5 : 0) }
                .shadow(color: Palette.line.opacity(isInk ? 0 : 0.28), radius: 12, y: 6)
                // A tap on a corner would otherwise reach what scrolls behind it.
                .contentShape(.rect)
        }
        .buttonStyle(.press(0.9))
        .opensPage(adds.sheet.id, radius: CGFloat(corners.square(62).radiusBehind), fill: Palette.add)
        .accessibilityLabel(adds.label)
        .accessibilityIdentifier("addButton")
    }

    private func item(_ page: AppModel.Page, _ title: LocalizedStringKey, _ jump: CometJump, @ViewBuilder symbol: () -> some View) -> some View {
        // The new tab gets its colour when the comet is there.
        let on = model.page == page, isLit = on && (isCalm || jump.hasArrived), icon = symbol()
        return Button {
            // Without a bounce: the page behind it slides along, and must not show an edge.
            withAnimation(.smooth(duration: 0.4)) { model.page = page }
        } label: {
            Group {
                if isInk {
                    // No words, only the symbol. The time of a quick task takes its place while one runs.
                    Group { if page == .quick, !model.quick.isEmpty { quickName.font(.system(size: 17, weight: on ? .regular : .light)).lineLimit(1).minimumScaleFactor(0.7) } else { icon } }
                        .font(.system(size: 22, weight: on ? .regular : .light)).frame(height: 28).offset(y: -5)
                } else {
                    VStack(spacing: 1) {
                        icon.font(.system(size: 20, weight: .medium)).frame(height: 24)
                        Group { if page == .quick { quickName } else { Text(title) } }.font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
            }
            .foregroundStyle(isInk ? (on ? Palette.ink : Palette.quietInk) : isLit ? stage.tabInk(crystal) : Palette.ink)
            .offset(y: jump.lift(of: page.rawValue))
            .frame(maxWidth: 70, minHeight: 52, maxHeight: 52)
            .background { if isCalm, !isInk { Capsule().fill(stage.tabFill(crystal)).opacity(on ? 1 : 0) } }
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.94))
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: on)
    }

    /// While something runs, it says how long the next one still has. So that can be seen from every page.
    @ViewBuilder private var quickName: some View {
        if let next = model.quick.first(where: { !model.quickDone.contains($0.id) }) {
            TimelineView(.periodic(from: next.start, by: 1)) { time in Text(QuickTask.clock(next.remaining(at: time.date))).monospacedDigit() }
        } else {
            Text("Quick")
        }
    }

    // MARK: XP that came in

    private var gainBubble: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .overlay {
                if let gain {
                    Text(gain.text)
                        .font(gain.isLevel ? .headline : .subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(isInk ? Palette.onInk : stage.tabInk(crystal))
                        .fixedSize()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(isInk ? Palette.ink : stage.tabFill(crystal), in: .capsule)
                        .shadow(color: .black.opacity(isInk ? 0 : 0.14), radius: 10, y: 4)
                        .id(gain.id)
                        .transition(reduceMotion ? .opacity : .asymmetric(insertion: .scale(scale: 0.5, anchor: .bottom).combined(with: .opacity).combined(with: .offset(y: 16)),
                                                                         removal: .opacity.combined(with: .offset(y: -18))))
                }
            }
            .offset(x: places.tabs[AppModel.Page.journey.rawValue], y: -26)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: gain) {
                guard let gain else { return }
                try? await Task.sleep(for: .seconds(gain.isLevel ? 2.6 : 1.5))
                if !Task.isCancelled { withAnimation(.smooth(duration: 0.4)) { self.gain = nil } }
            }
    }

    private func show(_ new: Gain) { withAnimation(.spring(duration: 0.45, bounce: 0.4)) { gain = new } }
}

/// Glass behind the tabs. In Ink they stand on the page itself.
private struct BarGround: ViewModifier {
    let isInk: Bool

    func body(content: Content) -> some View { if isInk { content } else { content.onGlass(in: .capsule) } }
}

/// The dot under the chosen tab in Ink. It hops from one to the next, and gives a little where it lands.
private struct InkDot: View {
    let tabs: [Double]
    let tab: Int
    let isCalm: Bool
    @State private var from: Int?
    @State private var hops = 0

    private struct Pose {
        /// How far it is on its way, and how flat it is.
        var way = 1.0, squash = 0.0
    }

    var body: some View {
        KeyframeAnimator(initialValue: Pose(), trigger: hops) { pose in
            let end = tabs[tab], start = from.map { tabs[$0] } ?? end, lift = sin(.pi * min(1, max(0, pose.way))) * min(34, 20 + abs(end - start) * 0.08)
            Circle()
                .fill(Palette.ink)
                .frame(width: 7, height: 7)
                .scaleEffect(x: 1 + 0.55 * pose.squash, y: 1 - 0.45 * pose.squash, anchor: .bottom)
                .position(x: start + (end - start) * pose.way, y: 50 - lift)
        } keyframes: { _ in
            KeyframeTrack(\.way) {
                MoveKeyframe(0)
                CubicKeyframe(0.5, duration: 0.2)
                CubicKeyframe(1, duration: 0.2)
            }
            KeyframeTrack(\.squash) {
                MoveKeyframe(0)
                LinearKeyframe(0, duration: 0.39)
                CubicKeyframe(1, duration: 0.07)
                SpringKeyframe(0, duration: 0.4, spring: .bouncy)
            }
        }
        .onChange(of: tab) { old, _ in
            from = isCalm ? nil : old
            if !isCalm { hops += 1 }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Keeps the comet's jump going from one picture to the next.
@MainActor private final class TabFlight {
    private var now: CometJump?
    private var last: Date?

    var isMoving: Bool { now?.isMoving ?? false }

    func go(to tab: Int) {
        now?.jump(to: tab)
        last = .now
    }
    func shine() {
        now?.shine()
        last = .now
    }
    func celebrate() {
        now?.celebrate()
        last = .now
    }

    func jump(at date: Date, stage: Stage, crystal: Crystal, tab: Int, places: CometJump.Places) -> CometJump {
        var jump = now.flatMap { $0.stage == stage && $0.crystal == crystal ? $0 : nil } ?? CometJump(stage: stage, crystal: crystal, tab: tab, places: places)
        jump.places = places
        if jump.isMoving, let last { jump.step(date.timeIntervalSince(last)) }
        last = date
        now = jump
        return jump
    }
}

extension Stage {
    /// The colours of the chosen tab. After level 50 they are those of the crystal.
    func tabFill(_ crystal: Crystal) -> Color {
        self == .dawnCrystal ? Palette.dynamic(crystal.highlight.hex, crystal.glow.darker.hex) : Palette.dynamic(highlight.hex, glow.darker.hex)
    }
    func tabInk(_ crystal: Crystal) -> Color {
        self == .dawnCrystal ? Palette.dynamic(crystal.text.hex, crystal.highlight.hex) : Palette.dynamic(text.hex, highlight.hex)
    }
}

/// Behind the chosen tab. It closes into the comet, and opens where the comet lands.
private struct TabHighlight: View {
    @Environment(\.colorScheme) private var scheme
    let jump: CometJump

    /// There once for each ground. When the ground below the bar changes, one fades into the other.
    var body: some View {
        ZStack {
            pill.environment(\.colorScheme, .light).opacity(scheme == .light ? 1 : 0)
            pill.environment(\.colorScheme, .dark).opacity(scheme == .dark ? 1 : 0)
        }
        .accessibilityHidden(true)
    }

    private var pill: some View {
        let shown = jump.highlight, stage = jump.stage
        return GeometryReader { geo in
            Capsule()
                .fill(fill)
                .overlay { shine.clipShape(.capsule) }
                .shadow(color: Color(stage == .dawnCrystal ? jump.crystal.glow : stage.glow).opacity(shown.glow > 0 ? shown.light : 0), radius: shown.glow / 2)
                .frame(width: max(1, shown.width), height: max(1, shown.height))
                .opacity(shown.opacity)
                // The places count from the edge of the bar, which is 4 further out.
                .position(x: shown.x - 4, y: geo.size.height / 2)
        }
        // It moves by itself, picture by picture.
        .transaction { $0.animation = nil }
    }

    private var fill: AnyShapeStyle {
        guard jump.stage == .dawnCrystal, jump.crystal.number % Crystal.count == 0 else { return AnyShapeStyle(jump.stage.tabFill(jump.crystal)) }
        let colours = [Palette.dynamic(0xFFE3AE, 0x6B4A1E), Palette.dynamic(0xFFDCCB, 0x6B3A28), Palette.dynamic(0xFFC9DA, 0x6B2F48), Palette.dynamic(0xD9DBFF, 0x3A3F78)]
        return AnyShapeStyle(LinearGradient(colors: colours, startPoint: .leading, endPoint: .trailing))
    }

    @ViewBuilder private var shine: some View {
        if let place = jump.shinePlace {
            GeometryReader { geo in
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0.75), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 34, height: geo.size.height * 1.6)
                    .rotationEffect(.degrees(18))
                    .position(x: -30 + (geo.size.width + 60) * place, y: geo.size.height / 2)
            }
        }
    }
}

/// Paints around the bar, above and below it. Taps go through.
private struct BarCanvas: View {
    let marks: [Mark]

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: BottomBar.margin, y: size.height / 2)
            context.paint(marks)
        }
        .frame(height: 360)
        .padding(.horizontal, -BottomBar.margin)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The light of dawn, rolling over the bar and the plus.
private struct DawnWave: View {
    let bands: [CometJump.Band]
    let tabs: CGFloat
    let lifts: (bar: Double, plus: Double)

    var body: some View {
        Canvas { context, size in
            guard !bands.isEmpty else { return }
            let middle = size.height / 2, bar = middle + CGFloat(lifts.bar), plus = middle + CGFloat(lifts.plus)
            var shape = Path(roundedRect: CGRect(x: 0, y: bar - 30, width: tabs, height: 60), cornerRadius: 30)
            shape.addRoundedRect(in: CGRect(x: size.width - 62, y: plus - 31, width: 62, height: 62), cornerSize: CGSize(width: 22, height: 22), style: .continuous)
            for band in bands {
                let stops = band.colours.map { Gradient.Stop(color: Color($0.colour).opacity($0.opacity), location: $0.place) }
                context.fill(shape, with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: band.from, y: 0), endPoint: CGPoint(x: band.to, y: 0)))
            }
        }
        .frame(height: 80)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A comet with three streaks behind it. Apple has no symbol for one.
struct CometGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + rect.width * x / 24, y: rect.minY + rect.height * y / 21) }
        return Path { path in
            path.addEllipse(in: CGRect(origin: point(1.5, 10.5), size: CGSize(width: rect.width * 9 / 24, height: rect.height * 9 / 21)))
            for (from, to) in [(point(8, 7), point(19, 1.5)), (point(13, 10), point(22, 5.2)), (point(14.5, 15.2), point(21, 11.4))] {
                path.move(to: from)
                path.addLine(to: to)
            }
        }
    }
}
