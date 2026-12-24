import SwiftUI
import DawnlineCore

/// Level 50, shown once. It covers everything, and ends with a button.
struct DawnView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flight = DawnFlight()
    @State private var isOpen = false

    private static let ink = Color(RGB(0x1C1B1F))
    private var isCalm: Bool { reduceMotion || TestSupport.isCalm }

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / DawnMoment.width
            TimelineView(.animation(paused: isCalm)) { time in
                let moment = flight.moment(at: time.date, height: geo.size.height / scale, isCalm: isCalm), look = moment.look
                ZStack(alignment: .top) {
                    LinearGradient(colors: [Color(look.top), Color(look.bottom)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: (look.ground + 30) / moment.height))
                    MarkCanvas(marks: moment.behind, width: DawnMoment.width)
                    DawnHill(top: look.ground * scale, scale: scale).fill(Color(look.hill))
                    MarkCanvas(marks: moment.front, width: DawnMoment.width)
                    VStack(spacing: 6) {
                        Text("Dawn Crystal").font(.system(size: 38, weight: .bold)).accessibilityAddTraits(.isHeader)
                        Text("Level 50. You reached the dawn.").font(.title3)
                    }
                    .foregroundStyle(Self.ink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .offset(y: geo.size.height * 0.6 + 18 * (1 - moment.words))
                    .opacity(moment.words)
                    VStack {
                        Spacer()
                        Button("Good morning") {
                            // Changes behind this one, and shows once it fades.
                            model.page = .journey
                            Task {
                                try? await Task.sleep(for: .milliseconds(80))
                                withAnimation(.easeInOut(duration: 0.5)) { model.change { $0.journey.sawDawn = true } }
                            }
                        }
                        .buttonStyle(MorphButtonStyle())
                        .accessibilityIdentifier("goodMorning")
                        .padding(.horizontal, 20)
                        .padding(.bottom, 40)
                        .offset(y: 26 * (1 - moment.button))
                        .opacity(moment.button)
                        .disabled(moment.button < 0.5)
                    }
                }
            }
        }
        .ignoresSafeArea()
        // Its sky is the same by day and by night, and so are the words on it.
        .environment(\.colorScheme, .light)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .task {
            if !isCalm { try? await Task.sleep(for: .seconds(DawnMoment.opensAfter)) }
            isOpen = true
        }
        .sensoryFeedback(.success, trigger: isOpen)
    }
}

/// Keeps the moment going from one picture to the next.
@MainActor private final class DawnFlight {
    private var now: DawnMoment?
    private var last: Date?

    func moment(at date: Date, height: Double, isCalm: Bool) -> DawnMoment {
        var moment = now.flatMap { $0.height == height ? $0 : nil } ?? DawnMoment(height: height, isOver: isCalm)
        if !isCalm, let last { moment.step(date.timeIntervalSince(last)) }
        last = date
        now = moment
        return moment
    }
}

private struct DawnHill: Shape {
    let top: Double, scale: Double

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: top + 32 * scale))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: top + 36 * scale), control: CGPoint(x: 200 * scale, y: top - 32 * scale))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: 0, y: rect.maxY))
        }
    }
}

/// After level 50: the crystal in the sky of the routine page, across from the sun. It sets while the routine runs.
struct SkyCrystal: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let crystal: Crystal
    let isUp: Bool
    /// The sun is on the left half, so the crystal is on the right.
    let isRight: Bool

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || TestSupport.isCalm || !isUp)) { time in
                MarkCanvas(marks: crystal.inSky(at: reduceMotion || TestSupport.isCalm ? 1.2 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)), width: 160)
            }
            .frame(width: 160, height: 160)
            .position(x: geo.size.width * (isRight ? 0.8 : 0.2), y: isUp ? -34 : 110)
            .opacity(isUp ? 1 : 0)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.3) : .smooth(duration: 1.1), value: isUp)
        .animation(.smooth(duration: 1.1), value: isRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
