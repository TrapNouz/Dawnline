import SwiftUI
import DawnlineCore

/// A task whose time can be taken: what it has in the routine now, then a clock that goes up, then the question whether the routine should use that time.
/// All three are equally high, so that nothing jumps and the big button stays under the thumb.
struct TrackCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: RoutineTask
    let place: Int
    let count: Int
    /// How high it can be. What doesn't fit scrolls.
    let room: CGFloat
    @State private var height: CGFloat = 520

    private enum Step { case ready, going, done }

    private var track: TimeTrack? { model.data.track.flatMap { $0.task == task.id ? $0 : nil } }
    private var step: Step { track.map { $0.isDone ? .done : .going } ?? .ready }

    var body: some View {
        let step = step
        ScrollView {
            VStack(spacing: 0) {
                Text("\(place) of \(count)")
                    .font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Palette.soft)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                    .padding(.leading, 6)
                    .opacity(step == .ready ? 1 : 0)
                    .accessibilityHidden(step != .ready)
                    .accessibilityIdentifier("cardPlace")
                Badge(symbol: step == .done ? "checkmark" : task.symbol, size: 96, scalloped: true, fill: task.tint.fill, ink: task.tint.ink).padding(.top, -16)
                title(step == .done ? "\(task.name) took" : task.name).padding(.top, 12)
                // On a small iPhone, everything still fits without scrolling.
                time.padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: room < 580 ? 132 : 178)
                buttons(step)
            }
            .padding(16)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .frame(height: min(height, room))
        .onDeckCard()
        .sensoryFeedback(trigger: step) { _, new in new == .going ? .impact(weight: .medium) : new == .done ? .success : nil }
        .sensoryFeedback(.success, trigger: task.length)
    }

    private func title(_ text: String) -> some View {
        ZStack {
            Text(text)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
                .id(text)
                .transition(.swap(reduceMotion))
        }
    }

    // MARK: The time

    private var time: some View {
        ZStack {
            if let track {
                VStack(spacing: 0) {
                    TimelineView(.periodic(from: track.start, by: 1)) { now in
                        let seconds = track.seconds(at: now.date)
                        BigNumber(text: QuickTask.clock(Double(seconds)), size: 88, countsDown: false)
                            .animation(reduceMotion || TestSupport.isCalm ? nil : .snappy(duration: 0.3), value: seconds)
                            .accessibilityLabel(Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))
                            .accessibilityAddTraits(track.isDone ? [] : .updatesFrequently)
                            .accessibilityIdentifier("trackClock")
                    }
                    ZStack {
                        if track.isDone { change(to: track.seconds(at: .now)).transition(.swap(reduceMotion)) } else { caption("\(task.lengthText) in your routine").transition(.swap(reduceMotion)) }
                    }
                }
                .transition(.swap(reduceMotion))
            } else {
                VStack(spacing: 2) {
                    BigNumber(text: task.lengthText, size: 54)
                    caption("in your routine now")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("trackLength")
                .transition(.swap(reduceMotion))
            }
        }
    }

    private func caption(_ text: String) -> some View { Text(text).font(.body).foregroundStyle(Palette.soft).multilineTextAlignment(.center) }

    /// "10 min → 7 min 32 sec"
    @ViewBuilder private func change(to seconds: Int) -> some View {
        if seconds == task.length {
            caption("Exactly as in your routine")
        } else {
            let old = Text(task.lengthText).strikethrough().foregroundStyle(Palette.soft), new = Text(RunSettings.text(seconds)).fontWeight(.semibold).foregroundStyle(Tint.orange.ink)
            // Below each other with very large text.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    old
                    Image(systemName: "arrow.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk)
                    new
                }
                VStack(spacing: 2) {
                    old
                    new
                }
            }
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(task.lengthText) in your routine now")
        }
    }

    // MARK: The buttons

    private func buttons(_ step: Step) -> some View {
        ZStack(alignment: .top) {
            // The highest of them makes the room for all.
            going.hidden()
            switch step {
            case .ready: ready.transition(.swap(reduceMotion))
            case .going: going.transition(.swap(reduceMotion))
            case .done: done.transition(.swap(reduceMotion))
            }
        }
    }

    private var ready: some View {
        VStack(spacing: 16) {
            Button { model.startTrack(of: task.id) } label: { Label("Track my time", systemImage: "stopwatch") }
                .buttonStyle(MorphButtonStyle(height: 60))
                .accessibilityIdentifier("startTrack")
            note("Do it while the time runs. Your routine can then use that exact time.")
        }
    }

    private var going: some View {
        VStack(spacing: 10) {
            Button { model.finishTrack() } label: { Label("Done", systemImage: "checkmark") }
                .buttonStyle(MorphButtonStyle(height: 60))
                .accessibilityIdentifier("finishTrack")
            Button("Cancel") { model.answerTrack(uses: false) }
                .buttonStyle(MorphButtonStyle(kind: .tonal, height: 54))
                .accessibilityIdentifier("cancelTrack")
            note("You can lock your iPhone. The time goes on.").padding(.top, 6)
        }
    }

    private var done: some View {
        VStack(spacing: 10) {
            Button("Use this time") { model.answerTrack(uses: true) }
                .buttonStyle(MorphButtonStyle(height: 60))
                .accessibilityIdentifier("useTrack")
            Button("Keep \(task.lengthText)") { model.answerTrack(uses: false) }
                .buttonStyle(MorphButtonStyle(kind: .tonal, height: 54))
                .accessibilityIdentifier("keepTrack")
            note("You can still change it on its card.").padding(.top, 6)
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.footnote).foregroundStyle(Palette.soft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
    }
}

/// On the page of the routine while the time of a task is taken, and until someone has said what to do with it. Opens its card.
struct TrackRow: View {
    let task: RoutineTask
    let track: TimeTrack
    /// Gets how far down the screen it is.
    let open: (CGFloat) -> Void
    @State private var y: CGFloat = 0

    var body: some View {
        Button { open(y) } label: {
            HStack(spacing: 14) {
                Badge(symbol: task.symbol, fill: task.tint.fill, ink: task.tint.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    Text(track.isDone ? "Use this time?" : "Your time is running").font(.subheadline).foregroundStyle(track.isDone ? Tint.orange.ink : Palette.soft).contentTransition(.opacity)
                }
                Spacer(minLength: 0)
                TimelineView(.periodic(from: track.start, by: 1)) { now in
                    Text(QuickTask.clock(Double(track.seconds(at: now.date)))).font(.title3.weight(.medium)).monospacedDigit().foregroundStyle(Palette.ink).lineLimit(1)
                }
                .layoutPriority(1)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .onCard()
        }
        .buttonStyle(.press)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { y = $0 }
        .accessibilityIdentifier("trackRow")
    }
}
