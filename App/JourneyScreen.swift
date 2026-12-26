import SwiftUI
import DawnlineCore

/// The third tab: your comet, your level and how far it is to the next one.
struct JourneyScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Another stage, tapped to have a look at it.
    @State private var looksAt: Stage?
    /// Counts the stages that were looked at. Each one gets a sky of its own.
    @State private var looks = 0

    private var journey: Journey { model.data.journey }
    private var shown: Stage { looksAt ?? journey.stage }

    var body: some View {
        // Read out here: inside the reader alone, a change can be missed.
        let journey = self.journey, hasSky = model.usesDawn(typeSize), isDay = hasSky && !model.isDark, isSoft = isDay && scheme == .dark, isNight = hasSky && model.isDark, ground = Palette.ground(on: isNight ? .night : .page)
        GeometryReader { geo in
            let scale = geo.size.width / CometScene.width, top = geo.safeAreaInsets.top
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        GlassIconButton(title: "How XP works", symbol: "questionmark") { model.sheet = .xp }.opensPage("xp", radius: 23)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .frame(height: max(60, 340 * scale - top), alignment: .top)
                    VStack(spacing: 22) {
                        heading
                        today
                        stages
                        if journey.stage == .dawnCrystal { crystals }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                    .background {
                        Hill().fill(ground)
                            // The ground goes on below, so no sky shows under it.
                            .overlay(alignment: .bottom) { ground.frame(height: 1000).offset(y: 999) }
                    }
                }
                .frame(minHeight: geo.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .coversStatusBar(isDeep: isSoft)
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    // Starts anew for every stage, so each one comes flying in. The new sky lies under the old one, which fades away.
                    Group {
                        if Appearance.shared.isInk { InkComet(stage: shown, isCalm: reduceMotion || TestSupport.isCalm) } else {
                            CometSky(stage: shown, journey: journey, isCalm: reduceMotion || TestSupport.isCalm, day: isDay ? DawnColors.cometDay(model.sky.phase, isSoft: isSoft) : nil)
                        }
                    }
                        .frame(height: CometScene.height * scale)
                        .id(looks)
                        .zIndex(Double(-looks))
                        .transition(.asymmetric(insertion: .identity, removal: .opacity))
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .background(ground)
                .ignoresSafeArea()
            }
        }
        // As light as the other tabs, by the sun.
        .environment(\.colorScheme, hasSky ? model.outside : scheme)
        .environment(\.cardGround, isNight ? .night : .page)
        .overlay { if isSoft { DawnColors.veil.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true).transition(.opacity) } }
    }

    // MARK: Level

    private var heading: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                ZStack {
                    Text(shown.name)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                        .id(shown)
                        .transition(.swap(reduceMotion))
                }
                Text(looksAt.map { "From level \($0.firstLevel)" } ?? "Level \(journey.level)")
                    .font(.body)
                    .foregroundStyle(Palette.soft)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("level")
            }
            if journey.level < Journey.topLevel || looksAt != nil {
                VStack(spacing: 8) {
                    LevelBar(part: looksAt == nil ? journey.fraction : min(1, Double(journey.xp) / Double(Journey.xp(toReach: shown.firstLevel))))
                    HStack {
                        Text("\(journey.xp) XP").contentTransition(.numericText())
                        Spacer(minLength: 8)
                        Text(wayToGo).contentTransition(.opacity).multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Palette.soft)
                    .padding(.horizontal, 6)
                }
                .accessibilityElement(children: .combine)
            } else {
                // No more levels, but the crystal goes on growing.
                VStack(spacing: 8) {
                    LevelBar(part: journey.rayFraction)
                    HStack {
                        Text("\(journey.rays) of \(Journey.raysForSun) small crystals").contentTransition(.numericText())
                        Spacer(minLength: 8)
                        Text("\(journey.xpToRay) XP to go").contentTransition(.numericText()).multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Palette.soft)
                    .padding(.horizontal, 6)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .animation(.smooth(duration: 0.4), value: journey.xp)
    }

    private var wayToGo: String {
        guard let looksAt else { return "\((journey.xpForLevel - journey.xpInLevel).formatted()) XP to level \(journey.level + 1)" }
        let left = Journey.xp(toReach: looksAt.firstLevel) - journey.xp
        return left > 0 ? "\(left.formatted()) XP to go" : "Reached"
    }

    // MARK: Today

    private var today: some View {
        // Reading the day empties it at midnight.
        let _ = model.today
        let streak = model.data.daysInARow(at: .now, calendar: model.calendar), earned = model.data.xpToday(at: .now, calendar: model.calendar)
        return HStack(spacing: 10) {
            card(streak == 1 ? "1 day" : "\(streak) days", "in a row").accessibilityIdentifier("streak")
            card("+\(earned) XP", "today").accessibilityIdentifier("xpToday")
        }
    }

    private func card(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.title3.weight(.bold)).foregroundStyle(Palette.ink).contentTransition(.numericText())
            Text(label).font(.subheadline).foregroundStyle(Palette.soft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onCard()
        .accessibilityElement(children: .combine)
    }

    // MARK: Stages

    private var stages: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(Stage.allCases, id: \.self) { stage in
                    let isReached = stage <= journey.stage
                    Button { look(at: stage) } label: {
                        Group { if Appearance.shared.isInk { InkStage(stage: stage) } else { StagePicture(stage: stage) } }
                            .opacity(isReached ? 1 : 0.45)
                            .padding(4)
                            .overlay { Circle().strokeBorder(Palette.line, lineWidth: 2.6).opacity(stage == shown ? 1 : 0) }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.press(0.9))
                    .accessibilityLabel(stage.name)
                    .accessibilityValue(isReached ? "Reached" : "From level \(stage.firstLevel)")
                    .accessibilityAddTraits(stage == shown ? .isSelected : [])
                }
            }
            .padding(.horizontal, -4)
            Text(journey.xp == 0 ? "Finish a task to get your first XP" : "Tap a stage to see it move").font(.subheadline).foregroundStyle(Palette.soft)
        }
        .sensoryFeedback(.selection, trigger: looksAt)
    }

    // MARK: After level 50

    private var crystals: some View {
        VStack(alignment: .leading, spacing: 14) {
            if journey.suns > 0 {
                Text("Flies between the tabs").sectionTitle()
                HStack(spacing: 10) {
                    ForEach(max(0, journey.suns + 1 - Crystal.count)...journey.suns, id: \.self) { number in
                        let isChosen = number == journey.flying.number
                        Button { withAnimation(.smooth) { model.change { $0.journey.chosenCrystal = number == journey.suns ? nil : number } } } label: {
                            MarkCanvas(marks: Crystal(number).small, width: 44, sky: .dawnCrystal)
                                .frame(width: 38, height: 38)
                                .clipShape(.circle)
                                .padding(4)
                                .overlay { Circle().strokeBorder(Palette.line, lineWidth: 2.6).opacity(isChosen ? 1 : 0) }
                                .contentShape(.rect)
                        }
                        .buttonStyle(.press(0.9))
                        .accessibilityLabel("Crystal \(number + 1)")
                        .accessibilityAddTraits(isChosen ? .isSelected : [])
                    }
                }
            }
            Toggle("Crystal on the Routine page", isOn: Binding(get: { !journey.hidesCrystal }, set: { shows in withAnimation(.smooth) { model.change { $0.journey.hidesCrystal = !shows } } }))
                .foregroundStyle(Palette.ink)
                .tint(Palette.tick)
                .linesSwitches()
                .padding(.horizontal, 18)
                .frame(minHeight: 56)
                .onCard()
                .accessibilityIdentifier("showsCrystal")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func look(at stage: Stage) {
        guard stage != shown else { return }
        withAnimation(.smooth(duration: 0.45)) {
            looksAt = stage == journey.stage ? nil : stage
            looks += 1
        }
    }
}

extension Stage {
    var name: String {
        switch self {
        case .stardust: "Stardust"
        case .meteor: "Meteor"
        case .comet: "Comet"
        case .brightComet: "Bright Comet"
        case .starShard: "Star Shard"
        case .crystal: "Crystal"
        case .dawnCrystal: "Dawn Crystal"
        }
    }
}

private struct LevelBar: View {
    let part: Double

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(Palette.quiet)
                .overlay(alignment: .leading) { Capsule().fill(Palette.line).frame(width: max(8, geo.size.width * part)) }
                .clipShape(.capsule)
        }
        .frame(height: 8)
        .animation(.smooth(duration: 0.6), value: part)
        .accessibilityHidden(true)
    }
}

/// The ground under the sky, a little higher in the middle.
private struct Hill: Shape {
    func path(in rect: CGRect) -> Path {
        let edge = rect.width * 34 / 390
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + edge))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + edge * 1.1), control: CGPoint(x: rect.minX + rect.width * 0.51, y: rect.minY - edge * 0.9))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
    }
}

// MARK: Drawing

/// The sky of a stage, with the comet flying in it.
struct CometSky: View {
    let stage: Stage
    /// For what has grown after level 50.
    let journey: Journey
    /// Nothing moves.
    let isCalm: Bool
    /// The colours of the sky by day. At night every stage has its own.
    let day: [Color]?
    @State private var flight: CometFlight

    init(stage: Stage, journey: Journey, isCalm: Bool, day: [Color]? = nil) {
        self.stage = stage
        self.journey = journey
        self.isCalm = isCalm
        self.day = day
        _flight = State(initialValue: CometFlight(stage, journey))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isCalm)) { time in
            MarkCanvas(marks: isCalm ? flight.still(isDay: day != nil) : flight.marks(at: time.date, isDay: day != nil), width: CometScene.width, sky: stage, day: day)
        }
        .accessibilityHidden(true)
    }
}

/// Keeps a flight going from one picture to the next.
@MainActor private final class CometFlight {
    private var scene: CometScene
    private var last: Date?

    /// For Reduce Motion.
    func still(isDay: Bool) -> [Mark] {
        if let last = stills[isDay] { return last }
        let marks = CometScene.still(scene.stage, crystal: scene.crystal, rays: scene.rays, suns: scene.suns, isDay: isDay)
        stills[isDay] = marks
        return marks
    }
    private var stills: [Bool: [Mark]] = [:]

    init(_ stage: Stage, _ journey: Journey) { scene = CometScene(stage: stage, crystal: journey.newest, rays: journey.rays, suns: journey.suns) }

    func marks(at date: Date, isDay: Bool) -> [Mark] {
        scene.isDay = isDay
        // The same moment twice changes nothing.
        scene.step(last.map { date.timeIntervalSince($0) } ?? 1.0 / 60)
        last = date
        return scene.marks
    }
}

private struct StagePicture: View {
    /// Worked out once, because the page shows all of them every time.
    private static let all = Dictionary(uniqueKeysWithValues: Stage.allCases.map { ($0, CometScene.small($0)) })
    let stage: Stage

    var body: some View {
        MarkCanvas(marks: Self.all[stage] ?? [], width: 44, sky: stage)
            .frame(width: 38, height: 38)
            .clipShape(.circle)
            .accessibilityHidden(true)
    }
}

// MARK: How it works

/// What pays XP, and how much of it came in today.
struct XPPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            PlainForm {
                Section {
                    row(.tasks, "Routine tasks", "2 XP a minute, 10 at most", "sunrise.fill", .orange)
                    row(.routine, "Whole routine", "3 or more tasks, all done", "checkmark", .green)
                    row(.todos, "To-dos", "3 XP each, after 10 minutes on your list", "checklist", .violet)
                    row(.water, "Water", "When you reach your goal", "drop.fill", .blue)
                    row(.streak, "Days in a row", "2 XP more every day", "flame.fill", .pink)
                } header: {
                    Text("Up to 100 XP a day")
                }
                Section {
                    note("hourglass", "XP pays for time that really went by. A task pays in full once you spent half of its time on it.")
                    note("forward.end.fill", "Pauses, skipped tasks and a changed clock pay nothing.")
                    note("arrow.up", "XP never goes down.")
                }
            }
            .navigationTitle("How XP works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { DoneButton() } }
        }
    }

    private func row(_ source: Journey.Source, _ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ symbol: String, _ tint: Tint) -> some View {
        let earned = model.data.xpToday(from: source, at: .now, calendar: model.calendar)
        return HStack(spacing: 14) {
            Badge(symbol: symbol, size: 40, fill: tint.fill, ink: tint.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(detail).font(.subheadline).foregroundStyle(Palette.soft)
            }
            Spacer(minLength: 0)
            Text("\(earned) of \(source.limit)").monospacedDigit().foregroundStyle(earned == source.limit ? Palette.tick : Palette.soft)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func note(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label { Text(text).foregroundStyle(Palette.ink) } icon: { Image(systemName: symbol).foregroundStyle(Palette.soft) }.padding(.vertical, 2)
    }
}
