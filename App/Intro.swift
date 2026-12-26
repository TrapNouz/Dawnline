import SwiftUI
import DawnlineCore

/// Shown once: what the app does, and the one question it asks.
struct IntroView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page = 0
    @State private var morning = MorningSettings(repeats: true, startsOnOpen: true)
    /// Where the land begins, from the top of the screen.
    @State private var land: Double?
    @State private var isLeaving = false

    private var isDawn: Bool { model.usesDawn(typeSize) }
    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }

    var body: some View {
        Group { if isDawn { dawn } else { classic } }.onAppear { morning.minutes = model.data.morning.minutes }
    }

    /// It begins at night. With every page the line climbs, and at the end the day takes all of it.
    private var dawn: some View {
        GeometryReader { geo in
            let below = Double(geo.size.height) + 200, line = isLeaving ? -160 : land.map { $0 + 8 } ?? below
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 8) {
                        bar
                        Spacer(minLength: 16)
                        ZStack { words.id(page).transition(.swap(reduceMotion)) }
                        Spacer(minLength: 24)
                    }
                    .environment(\.colorScheme, .dark)
                    VStack(spacing: 24) {
                        ZStack { block.id(page).transition(.swap(reduceMotion)) }
                        // The last page has less to say, and its line is the highest all the same.
                        if page == 2 { Spacer(minLength: 0) }
                        dots
                        ZStack { buttons.transition(.swap(reduceMotion)) }
                    }
                    .padding(.top, 52)
                    .frame(minHeight: page == 2 ? geo.size.height * 0.66 : 0)
                    // Only as high as it has to be. The rest is night.
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: Double.self) { Double($0.frame(in: .global).minY) } action: { land = $0 }
                    .environment(\.colorScheme, .light)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 20)
                .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .opacity(isLeaving ? 0 : 1)
            .allowsHitTesting(!isLeaving)
            .background { GlidingDawn(place: DawnFollower.Place(top: line, sun: [0.14, 0.5, 0.86][page]), isSoft: scheme == .dark, isCalm: isCalm).ignoresSafeArea() }
        }
    }

    /// The look of before. The sun moves along as the pages turn.
    private var classic: some View {
        MorningPage(phase: [.dawn, .morning, .day][page]) {
            VStack(spacing: 8) {
                bar
                Spacer(minLength: 16)
                ZStack { words.id(page).transition(.swap(reduceMotion)) }
                Spacer(minLength: 56)
            }
        } line: {
            HorizonView(progress: [0.14, 0.5, 0.86][page])
        } bottom: {
            VStack(spacing: 24) {
                ZStack { block.id(page).transition(.swap(reduceMotion)) }
                dots
                ZStack { buttons.transition(.swap(reduceMotion)) }
            }
        }
    }

    private var bar: some View {
        HStack {
            if page > 0 { GlassIconButton(title: "Back", symbol: "chevron.left") { turn(to: page - 1) } }
            Spacer()
            if page < 2 {
                Button("Skip") { finish(with: nil) }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(minWidth: 44, minHeight: 46)
            }
        }
        .frame(minHeight: 46)
    }

    @ViewBuilder private var block: some View {
        switch page {
        case 0: promise
        case 1: contents
        default: question
        }
    }

    /// The day goes over all of it first. Then the app is there.
    private func finish(with morning: MorningSettings?) {
        guard isDawn, !isCalm else { return withAnimation(.smooth) { model.finishIntro(with: morning) } }
        withAnimation(.smooth(duration: 0.35)) { isLeaving = true }
        Task {
            // Just as the light goes past the top, so that nobody looks at an empty screen.
            try? await Task.sleep(for: .seconds(0.42))
            withAnimation(.smooth(duration: 0.5)) { model.finishIntro(with: morning) }
        }
    }

    private func turn(to new: Int) { withAnimation(.smooth(duration: 0.6)) { page = new } }

    private var words: some View {
        VStack(spacing: 8) {
            Text(["Dawnline", "All in one place", "Start on time?"][page])
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text([isDawn ? "Night turns into day, one task at a time." : "Your routine, one task at a time.", "Use as much or as little of it as you like.", "Dawnline can tell you when your routine starts."][page])
                .font(.title3)
                .foregroundStyle(Palette.ink.opacity(0.8))
        }
        .multilineTextAlignment(.center)
    }

    private var promise: some View {
        Text("Give each task its own time. After it comes a short cooldown, as long as you like, and then the next one starts by itself.")
            .foregroundStyle(Palette.soft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
    }

    private var contents: some View {
        Rows(fill: Palette.card) {
            row(0, "sun.horizon.fill", .orange, "Routine", "Timed tasks, one after another")
            row(1, "checklist", .green, "To-do", "Tasks, lists and folders")
            row(2, "timer", .pink, "Quick", "Small tasks, gone when the time is up")
            row(3, "drop.fill", .blue, "Water", "Count your bottles along the way")
            row(4, "link", .violet, "Your other apps", "Calendar, Reminders, Obsidian")
        }
    }

    private func row(_ index: Int, _ symbol: String, _ tint: Tint, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            Badge(symbol: symbol, fill: tint.fill, ink: tint.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(detail).font(.subheadline).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .tile(index, of: 5, fill: Palette.card, line: 72)
        .accessibilityElement(children: .combine)
    }

    private var question: some View {
        VStack(spacing: 14) {
            Rows(fill: Palette.card) {
                DatePicker("Start time", selection: $morning.minutes.time(in: model.calendar), displayedComponents: .hourAndMinute)
                    .fontWeight(.medium)
                    .modifier(QuestionRow(index: 0))
                Toggle(isOn: $morning.repeats) { label("Remind me every 2 minutes", "For up to an hour, until you open it") }
                    .modifier(QuestionRow(index: 1))
                    .accessibilityIdentifier("introRepeats")
                Toggle(isOn: $morning.startsOnOpen) { label("Start when I open the app", "Once a day, around that time") }
                    .modifier(QuestionRow(index: 2))
                    .accessibilityIdentifier("introStartsOnOpen")
            }
            .foregroundStyle(Palette.ink)
            Text("The time only starts running once you open the app. You can change this in Settings.")
                .font(.subheadline)
                .foregroundStyle(Palette.soft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func label(_ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).fontWeight(.medium)
            Text(detail).font(.subheadline).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Capsule().fill(index == page ? Palette.line : Palette.quietInk.opacity(0.3)).frame(width: index == page ? 22 : 7, height: 7)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Page \(page + 1) of 3")
    }

    @ViewBuilder private var buttons: some View {
        if page < 2 {
            Button("Continue") { turn(to: page + 1) }.buttonStyle(MorphButtonStyle()).accessibilityIdentifier("continue")
        } else {
            HStack(spacing: 8) {
                Button("Not now") { finish(with: nil) }.buttonStyle(MorphButtonStyle(kind: .tonal))
                Button("Turn on") {
                    morning.reminds = true
                    finish(with: morning)
                }
                .buttonStyle(MorphButtonStyle())
            }
        }
    }
}

private struct QuestionRow: ViewModifier {
    let index: Int
    func body(content: Content) -> some View {
        content
            .tint(Palette.tick)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minHeight: 58)
            .tile(index, of: 3, fill: Palette.card)
    }
}
