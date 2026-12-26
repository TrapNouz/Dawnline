import AppIntents
import SwiftUI
import DawnlineCore

/// What can tell the app that someone got up. By itself it can't notice that: iOS lets an app sleep all night.
enum WakeWay: String, CaseIterable, Identifiable {
    case steps, alarm, sleep, charger

    /// Waiting for steps takes iOS 27, which lets an action go on for that long.
    @MainActor static var possible: [WakeWay] {
        guard #available(iOS 27, *), Pedometer.isThere else { return allCases.filter { $0 != .steps } }
        return allCases
    }

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .steps: "First steps"
        case .alarm: "Alarm"
        case .sleep: "Sleep"
        case .charger: "Charger"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .steps: "You start to walk"
        case .alarm: "You stop it"
        case .sleep: "You wake up"
        case .charger: "You unplug it"
        }
    }

    var symbol: String {
        switch self {
        case .steps: "figure.walk"
        case .alarm: "alarm.fill"
        case .sleep: "bed.double.fill"
        case .charger: "powerplug.fill"
        }
    }

    var tint: Tint {
        switch self {
        case .steps: .green
        case .alarm: .orange
        case .sleep: .violet
        case .charger: .blue
        }
    }

    /// What it needs, or who it is good for.
    var hint: LocalizedStringKey {
        switch self {
        case .steps: "Take your iPhone along, or it can't count. While Dawnline waits, iOS shows that on your Lock Screen."
        case .alarm: "Works with the alarms of the Clock app."
        case .sleep: "Works with the sleep schedule of the Health app."
        case .charger: "Good if your iPhone charges beside your bed."
        }
    }

    /// How to set it up in Apple's Shortcuts app.
    var guide: [LocalizedStringKey] {
        guard #available(iOS 27, *) else {
            // Before iOS 27, automations had a page of their own.
            let trigger: LocalizedStringKey = switch self {
            case .steps, .alarm: "Tap **+**, then **Alarm**, and choose **Is Stopped**."
            case .sleep: "Tap **+**, then **Sleep**, and choose **Waking Up**."
            case .charger: "Tap **+**, then **Charger**, and choose **Is Disconnected**."
            }
            return ["Open the Shortcuts app and go to **Automation**.", trigger, "Choose **Run Immediately**, then continue.", "Search for **Dawnline** and choose **I'm up**."]
        }
        let start: LocalizedStringKey = "Open the Shortcuts app and tap **+**."
        return switch self {
        case .steps: [start, "Tap **Automation**, then **Time of Day**.", "Tap **Time** and pick one a little before you get up.", "Search for **Dawnline** and choose **Wait for my first steps**."]
        case .alarm: [start, "Tap **Automation**, then **Alarm**.", "Tap **Goes Off** and choose **Is Stopped**.", "Search for **Dawnline** and choose **I'm up**."]
        case .sleep: [start, "Tap **Automation**, then **Sleep**.", "Tap **Wind Down Begins** and choose **Waking Up**.", "Search for **Dawnline** and choose **I'm up**."]
        case .charger: [start, "Tap **Automation**, then **Charger**.", "Choose **Is Disconnected**.", "Search for **Dawnline** and choose **I'm up**."]
        }
    }
}

/// A notification as soon as someone is up. Shows what it looks like, and how to set it up.
struct WakePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var way = WakeWay.possible[0]
    /// Counts up whenever the notification should drop in again.
    @State private var turn = 0
    @State private var canCount = Pedometer.isAllowed

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 14) {
                    WakePicture(notice: model.upSample, way: way, turn: turn)
                    Text("As soon as you're up, Dawnline tells you that your routine is ready.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.soft)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("What tells Dawnline?").sectionTitle().padding(.leading, 16)
                    choices
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Set it up once").sectionTitle().padding(.leading, 16)
                    if way == .steps, !canCount { permission }
                    guide
                    Text(way.hint).font(.subheadline).foregroundStyle(Palette.soft).padding(.horizontal, 16)
                    ShortcutsLink().frame(maxWidth: .infinity).padding(.top, 4)
                }
                VStack(spacing: 12) {
                    tryIt
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(Palette.soft)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                }
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle("When you get up")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: way)
        .animation(.smooth, value: canCount)
        // The permission may have changed in the Settings app.
        .onChange(of: scenePhase) { canCount = Pedometer.isAllowed }
    }

    private var note: LocalizedStringKey {
        if let last = model.data.morning.upSignal { return "Dawnline last heard that you were up \(last.formatted(.relative(presentation: .named)))." }
        return "It comes once a morning, in the hours around your start time, and never when your routine is already going."
    }

    // MARK: Parts

    private var choices: some View {
        let ways = WakeWay.possible, columns = typeSize.isAccessibilitySize ? 1 : ways.count == 4 ? 2 : 3
        return VStack(spacing: 14) {
            ForEach(Array(stride(from: 0, to: ways.count, by: columns)), id: \.self) { start in
                HStack(spacing: 14) { ForEach(ways[start..<min(start + columns, ways.count)]) { choice($0) } }
            }
        }
    }

    private func choice(_ each: WakeWay) -> some View {
        let on = each == way
        return Button {
            turn += 1
            withAnimation(.smooth(duration: 0.3)) { way = each }
        } label: {
            VStack(spacing: 10) {
                Badge(symbol: each.symbol, size: 48, scalloped: on, isChosen: on, fill: each.tint.fill, ink: each.tint.ink)
                VStack(spacing: 2) {
                    HStack(spacing: 6) {
                        Text(each.title).font(.body.weight(on ? .semibold : .medium)).foregroundStyle(Palette.ink)
                        if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.tick).transition(.scale.combined(with: .opacity)) }
                    }
                    Text(each.detail).font(.footnote).foregroundStyle(Palette.soft).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 18)
            .onCard(Palette.tile)
            .overlay { CornerShape(corners.card()).strokeBorder(Palette.tick, lineWidth: on ? 2.5 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(each.title)
        .accessibilityHint(each.detail)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("way \(each.rawValue)")
    }

    private var guide: some View {
        VStack(spacing: 0) {
            ForEach(Array(way.guide.enumerated()), id: \.offset) { index, step in
                GuideStep(number: index + 1, text: step).padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 6)
        .onCard(Palette.tile)
    }

    private var permission: some View {
        row("figure.walk", .green, Pedometer.isBlocked ? "Turn on Motion & Fitness" : "Let Dawnline count your steps", "They stay on your iPhone", id: "allowSteps") {
            if Pedometer.isBlocked {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } else {
                Task {
                    await Pedometer.ask()
                    canCount = Pedometer.isAllowed
                }
            }
        }
    }

    private var tryIt: some View {
        row("bell.fill", .orange, model.notificationsBlocked ? "Turn on notifications" : "Send me one now", model.notificationsBlocked ? "They are off for Dawnline" : "To see and hear it", id: "sendOne") {
            if model.notificationsBlocked {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            } else {
                Task { await model.sendUpSample() }
            }
        }
    }

    private func row(_ symbol: String, _ tint: Tint, _ title: LocalizedStringKey, _ detail: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Badge(symbol: symbol, fill: tint.fill, ink: tint.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    Text(detail).font(.subheadline).foregroundStyle(Palette.soft)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.98))
        .onCard(Palette.tile)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

/// One numbered step of a guide.
struct GuideStep: View {
    let number: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(spacing: 14) {
            Text("\(number)")
                .font(.headline)
                .foregroundStyle(Palette.toneInk)
                .frame(width: 36, height: 36)
                .background { ScallopShape(amount: 1).fill(Palette.tone) }
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A small lock screen: the sun comes up, and the notification drops in.
private struct WakePicture: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.corners) private var corners
    let notice: PlannedNotification
    let way: WakeWay
    /// Starts it again whenever it changes.
    let turn: Int
    @State private var isHere = false

    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }

    var body: some View {
        let shown = isHere || isCalm
        banner
            .offset(y: shown ? 0 : -130)
            .opacity(shown ? 1 : 0)
            .padding(12)
            .padding(.bottom, 96)
            .frame(maxWidth: .infinity)
            .background {
                VStack(spacing: 0) {
                    Color.clear
                    HorizonView(progress: shown ? 0.5 : 0.16)
                    Palette.ground.frame(height: 26)
                }
                .background { SkyView(phase: .morning) }
            }
            .overlay(alignment: .bottom) {
                Badge(symbol: way.symbol, size: 46, scalloped: true, fill: way.tint.fill, ink: way.tint.ink)
                    .symbolEffect(.bounce, value: turn)
                    .padding(.bottom, 14)
            }
            .clipShape(CornerShape(corners.card()))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(notice.title). \(notice.body)")
            .task(id: turn) {
                guard !isCalm else { return }
                withAnimation(.smooth(duration: 0.2)) { isHere = false }
                try? await Task.sleep(for: .milliseconds(turn == 0 ? 600 : 420))
                withAnimation(.spring(duration: 0.65, bounce: 0.28)) { isHere = true }
            }
    }

    private var banner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image((AppIcon.current ?? .dawn).preview).resizable().scaledToFit().frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(notice.title).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    Text("now").font(.caption).foregroundStyle(Palette.soft)
                }
                Text(notice.body).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 24, style: .continuous))
    }
}
