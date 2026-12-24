import SwiftUI
import DawnlineCore

/// Lets someone choose how cards and buttons are shaped. The whole app follows at once, this page too.
struct CornerPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Counts up when a style is chosen, so that it draws itself again.
    @State private var turns: [CornerStyle: Int] = [:]

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : 2, styles = CornerStyle.allCases
        ScrollView {
            VStack(spacing: 14) {
                ForEach(Array(stride(from: 0, to: styles.count, by: columns)), id: \.self) { start in
                    HStack(spacing: 14) {
                        ForEach(start..<min(start + columns, styles.count), id: \.self) { place in choice(styles[place], place: place) }
                    }
                }
                Text("Changes the cards, rows and buttons on your pages. Settings keep the look of iOS.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.soft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle("Corners")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: corners)
    }

    private func choice(_ style: CornerStyle, place: Int) -> some View {
        let on = style == corners, shape = CornerShape(corners.card())
        return Button {
            turns[style, default: 0] += 1
            withAnimation(.spring(duration: 0.45, bounce: 0.2)) { model.change { $0.corners = style } }
        } label: {
            VStack(spacing: 14) {
                CornerPicture(style: style, turn: turns[style] ?? 0, delay: 0.25 + 0.14 * Double(place))
                VStack(spacing: 2) {
                    HStack(spacing: 6) {
                        Text(style.title).font(.body.weight(on ? .semibold : .medium)).foregroundStyle(Palette.ink)
                        if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.tick).transition(.scale.combined(with: .opacity)) }
                    }
                    Text(style.detail).font(.footnote).foregroundStyle(Palette.soft).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 20)
            .onCard(Palette.tile)
            .overlay { shape.strokeBorder(Palette.tick, lineWidth: on ? 2.5 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style.title)
        .accessibilityHint(style.detail)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("corners \(style.rawValue)")
    }
}

extension CornerStyle {
    var title: LocalizedStringKey {
        switch self {
        case .smooth: "Smooth"
        case .stacked: "Stacked"
        case .round: "Round"
        case .crisp: "Crisp"
        case .leaf: "Leaf"
        case .cut: "Cut"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .smooth: "As on your iPhone"
        case .stacked: "Wide outside, tight inside"
        case .round: "Soft and full"
        case .crisp: "Neat and straight"
        case .leaf: "Two wide, two tight"
        case .cut: "One clean slice"
        }
    }
}

/// Three small rows in one style. A line runs around them once, then they fill in, each style in a way of its own.
struct CornerPicture: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: CornerStyle
    /// Starts it again whenever it changes.
    let turn: Int
    /// How long it waits the first time, in seconds.
    let delay: Double
    @State private var plays = 0

    private struct Pose {
        /// How much of the outline is drawn, how far the rows are there, and how much of the outline is left.
        var line = 0.0
        var fill = 0.0
        var rest = 1.0
    }

    private static let row = CGSize(width: 112, height: 24)
    /// The rows are smaller than real ones. Their corners are too, but not quite as much, or the styles would look alike.
    private static let scale = 0.46

    var body: some View {
        Group {
            if reduceMotion || TestSupport.isCalm {
                picture(Pose(line: 1, fill: 1, rest: 0))
            } else {
                let wait = turn == 0 ? delay : 0.01, bounce = entrance.bounce
                KeyframeAnimator(initialValue: Pose(), trigger: plays) { picture($0) } keyframes: { _ in
                    KeyframeTrack(\.line) {
                        MoveKeyframe(0)
                        LinearKeyframe(0, duration: wait)
                        CubicKeyframe(1, duration: 0.95)
                    }
                    KeyframeTrack(\.fill) {
                        MoveKeyframe(0)
                        LinearKeyframe(0, duration: wait + 0.75)
                        SpringKeyframe(1, duration: 0.8, spring: Spring(duration: 0.5, bounce: bounce))
                    }
                    KeyframeTrack(\.rest) {
                        MoveKeyframe(1)
                        LinearKeyframe(1, duration: wait + 1.1)
                        LinearKeyframe(0, duration: 0.5)
                    }
                }
                .onAppear { plays += 1 }
                .onChange(of: turn) { plays += 1 }
            }
        }
        .frame(width: Self.row.width + 8, height: 3 * Self.row.height + 18)
        .accessibilityHidden(true)
    }

    private func picture(_ pose: Pose) -> some View {
        VStack(spacing: style.gap * 0.7 + (1 - pose.fill) * entrance.parts) {
            ForEach(0..<3, id: \.self) { row($0, pose) }
        }
        .scaleEffect(1 - (1 - pose.fill) * entrance.shrinks)
        .rotationEffect(.degrees((1 - pose.fill) * entrance.turns))
        .overlay { outline(pose) }
    }

    private func row(_ index: Int, _ pose: Pose) -> some View {
        let corners = style.card(index, of: 3).scaled(Self.scale * (entrance.grows ? min(1, pose.fill) : 1))
        return HStack(spacing: 7) {
            Circle().fill(Palette.line).frame(width: 11, height: 11)
            Capsule().fill(Palette.ink.opacity(0.32)).frame(width: [44, 58, 36][index], height: 5)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .frame(width: Self.row.width, height: Self.row.height)
        .background(Palette.quiet, in: CornerShape(corners))
        .overlay(alignment: .bottom) { if style.joinsRows, index < 2 { Palette.ink.opacity(0.1).frame(height: 1).padding(.leading, 27) } }
        .opacity(min(1, max(0, pose.fill * 1.6)))
        .offset(x: (1 - pose.fill) * entrance.slides * Double(index + 1))
    }

    /// Around the card when the rows share one, and around each row when they don't.
    private func outline(_ pose: Pose) -> some View {
        VStack(spacing: style.gap * 0.7) {
            ForEach(0..<(style.joinsRows ? 1 : 3), id: \.self) { index in
                CornerShape((style.joinsRows ? style.card() : style.card(index, of: 3)).scaled(Self.scale))
                    .trim(from: 0, to: pose.line)
                    .stroke(Palette.tick, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                    .frame(width: Self.row.width, height: style.joinsRows ? 3 * Self.row.height : Self.row.height)
            }
        }
        .opacity(pose.line > 0 ? pose.rest : 0)
    }

    /// How the rows come in once the line is drawn: smaller, turned, apart, from the side, or with corners that are cut only then.
    private var entrance: (shrinks: Double, turns: Double, parts: Double, slides: Double, grows: Bool, bounce: Double) {
        switch style {
        case .smooth: (0.1, 0, 0, 0, false, 0.1)
        case .stacked: (0, 0, 9, 0, false, 0.25)
        case .round: (0.4, 0, 0, 0, false, 0.45)
        case .crisp: (0, 0, 0, -9, false, 0)
        case .leaf: (0.2, -14, 0, 0, false, 0.4)
        case .cut: (0, 0, 0, 0, true, 0.2)
        }
    }
}
