import AppIntents
import DawnlineCore
import SwiftUI
import WidgetKit

/// All of it, as a card on the Lock Screen. iOS cuts off what is higher than 160 points.
struct LockCard: View {
    let face: IslandFace

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 13) {
                IslandBadge(face: face, size: 46)
                IslandWords(face: face)
                Spacer(minLength: 0)
                IslandClock(clock: face.clock, size: 40, isInk: face.isInk)
            }
            IslandSteps(face: face)
            IslandButtons(face: face)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

/// The symbol on the soft scalloped badge of the app.
struct IslandBadge: View {
    let face: IslandFace
    let size: CGFloat

    var body: some View {
        Image(systemName: face.symbol)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(Night.ink(face.isWater, face.isInk))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background(Night.fill(face.isWater, face.isInk), in: ScallopShape(amount: 1))
            .accessibilityHidden(true)
    }
}

struct IslandWords: View {
    let face: IslandFace
    /// In the open island they stand in the middle, under the camera.
    var alignment = HorizontalAlignment.leading

    var body: some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(face.title).font(.headline).foregroundStyle(.white)
            if !face.detail.isEmpty { Text(face.detail).font(.subheadline).foregroundStyle(Night.soft) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .contentTransition(.opacity)
        // Dims from the tap on a button until the card has changed, so the tap is answered at once.
        .invalidatableContent()
        .accessibilityElement(children: .combine)
    }
}

/// iOS counts for us, also while the app sleeps. A text that counts takes all the room there is, so it gets just enough for its digits.
struct IslandClock: View {
    let clock: IslandFace.Clock
    let size: CGFloat
    var weight = Font.Weight.light
    var ink = Color.white
    /// Beside the camera there is only room for the number itself.
    var isSmall = false
    var isInk = false

    var body: some View {
        switch clock {
        case .down(let start, let end): digits(Text(timerInterval: start...end, countsDown: true))
        case .up(let start): digits(Text(timerInterval: start...start.addingTimeInterval(Double(RoutineTask.longest)), countsDown: false))
        case .still(let text): digits(Text(text))
        case .part(let part, let count):
            if isSmall { Text("\(count)").font(.system(size: size, weight: weight)).monospacedDigit().foregroundStyle(ink) } else {
                ZStack {
                    Circle().stroke(Night.quiet, lineWidth: 5)
                    Circle().trim(from: 0, to: part).stroke(Night.light(false, isInk), style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                }
                .frame(width: size, height: size)
                .accessibilityHidden(true)
            }
        case .none: EmptyView()
        }
    }

    private func digits(_ text: Text) -> some View {
        text
            .font(.system(size: size, weight: weight))
            .monospacedDigit()
            .foregroundStyle(ink)
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .invalidatableContent()
            .frame(width: size * (clock.isLong ? 4.2 : 2.9), alignment: .trailing)
    }
}

/// How far the routine is. Each piece and each ring fills when its time comes, without the app.
struct IslandSteps: View {
    let face: IslandFace

    var body: some View {
        if !face.rings.isEmpty {
            HStack(spacing: 0) {
                ForEach(Array(face.rings.enumerated()), id: \.offset) { index, step in
                    if index > 0 { Spacer(minLength: 4) }
                    ZStack {
                        Circle().stroke(Night.quiet, lineWidth: 3)
                        ProgressView(timerInterval: step.start...step.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                            .progressViewStyle(.circular)
                            .tint(Night.light(step.isWater, face.isInk))
                        Image(systemName: step.symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(Night.ink(step.isWater, face.isInk))
                    }
                    .frame(width: 36, height: 36)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(step.name)
                }
            }
        } else if !face.pieces.isEmpty {
            HStack(spacing: 5) {
                ForEach(Array(face.pieces.enumerated()), id: \.offset) { _, piece in
                    switch piece {
                    case .full: bar(1)
                    case .still(let part): bar(part)
                    case .filling(let start, let end):
                        ProgressView(timerInterval: start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                            .progressViewStyle(.linear)
                            .tint(Night.light(false, face.isInk))
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func bar(_ part: Double) -> some View { ProgressView(value: min(1, max(0, part))).progressViewStyle(.linear).tint(Night.light(false, face.isInk)) }
}

struct IslandButtons: View {
    let face: IslandFace

    var body: some View {
        if !face.buttons.isEmpty {
            HStack(spacing: 9) {
                ForEach(face.buttons, id: \.self) { button in
                    Button(intent: IslandPress(button, on: face.subject)) {
                        Label(title(of: button), systemImage: symbol(of: button)).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 38)
                    }
                    .buttonStyle(IslandButtonStyle(isMain: button == face.buttons.first))
                }
            }
        }
    }

    private func title(of button: IslandButton) -> LocalizedStringKey {
        switch button {
        case .done: "Done"
        case .pause: "Pause"
        case .resume: "Go on"
        case .next: "Start now"
        case .more: "5 more minutes"
        case .use: "Use this time"
        case .keep: "Keep \(face.usual)"
        }
    }

    private func symbol(of button: IslandButton) -> String {
        switch button {
        case .done, .use: "checkmark"
        case .pause: "pause.fill"
        case .resume, .next: "play.fill"
        case .more: "plus"
        case .keep: "arrow.uturn.backward"
        }
    }
}

private struct IslandButtonStyle: ButtonStyle {
    let isMain: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isMain ? Color(red: 0.09, green: 0.09, blue: 0.1) : .white)
            .background(isMain ? Color.white : Night.quiet, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// When another app shares the Dynamic Island, there is only room for a small ring.
struct IslandRing: View {
    let face: IslandFace

    var body: some View {
        switch face.clock {
        case .down(let start, let end):
            ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { Image(systemName: face.symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(Night.ink(face.isWater, face.isInk)) }
                .progressViewStyle(.circular)
                .tint(Night.light(face.isWater, face.isInk))
        case .part(_, let count): Text("\(count)").font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(Night.ink(false, face.isInk))
        case .up, .still, .none: Image(systemName: face.symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(Night.ink(face.isWater, face.isInk))
        }
    }
}
