import SwiftUI
import DawnlineCore

/// Shown once: what the app does, and the one question it asks. The sun moves along as the pages turn.
struct IntroView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    @State private var morning = MorningSettings(repeats: true, startsOnOpen: true)

    var body: some View {
        MorningPage(phase: [.dawn, .morning, .day][page]) {
            VStack(spacing: 8) {
                HStack {
                    if page > 0 { GlassIconButton(title: "Back", symbol: "chevron.left") { turn(to: page - 1) } }
                    Spacer()
                    if page < 2 {
                        Button("Skip") { withAnimation(.smooth) { model.finishIntro(with: nil) } }
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Palette.ink)
                            .frame(minWidth: 44, minHeight: 46)
                    }
                }
                .frame(minHeight: 46)
                Spacer(minLength: 16)
                ZStack { words.id(page).transition(.swap(reduceMotion)) }
                Spacer(minLength: 56)
            }
        } line: {
            HorizonView(progress: [0.14, 0.5, 0.86][page])
        } bottom: {
            VStack(spacing: 24) {
                ZStack {
                    Group { switch page {
                    case 0: promise
                    case 1: contents
                    default: question
                    } }
                    .id(page)
                    .transition(.swap(reduceMotion))
                }
                dots
                ZStack { buttons.transition(.swap(reduceMotion)) }
            }
        }
        .onAppear { morning.minutes = model.data.morning.minutes }
    }

    private func turn(to new: Int) { withAnimation(.smooth(duration: 0.6)) { page = new } }

    private var words: some View {
        VStack(spacing: 8) {
            Text(["Dawnline", "All in one place", "Start on time?"][page])
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text(["Your routine, one task at a time.", "Use as much or as little of it as you like.", "Dawnline can tell you when your routine starts."][page])
                .font(.title3)
                .foregroundStyle(Palette.ink.opacity(0.8))
        }
        .multilineTextAlignment(.center)
    }

    private var promise: some View {
        Text("Give each task its own time. When that time is up, the next one starts by itself. Finish early, and the rest is free time.")
            .foregroundStyle(Palette.soft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
    }

    private var contents: some View {
        VStack(spacing: 3) {
            row(0, "sun.horizon.fill", .orange, "Routine", "Timed tasks, one after another")
            row(1, "checklist", .green, "To-do", "Reminders, lists and folders")
            row(2, "drop.fill", .blue, "Water", "Count your bottles along the way")
            row(3, "link", .violet, "Your other apps", "Calendar, Reminders, Obsidian")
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
        .background(Palette.quiet.opacity(0.6), in: TileShape.make(index: index, count: 4))
        .accessibilityElement(children: .combine)
    }

    private var question: some View {
        VStack(spacing: 14) {
            VStack(spacing: 3) {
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
                Button("Not now") { withAnimation(.smooth) { model.finishIntro(with: nil) } }.buttonStyle(MorphButtonStyle(kind: .tonal))
                Button("Turn on") {
                    morning.reminds = true
                    withAnimation(.smooth) { model.finishIntro(with: morning) }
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
            .background(Palette.quiet.opacity(0.6), in: TileShape.make(index: index, count: 3))
    }
}
