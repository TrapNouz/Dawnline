import SwiftUI
import DawnlineCore

/// Lets someone choose how a routine task opens: as a card among the others, or on one plain page.
struct EditStylePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Counts up when a style is chosen, so that it moves again.
    @State private var turns: [EditStyle: Int] = [:]

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(spacing: 14))
        ScrollView {
            VStack(spacing: 20) {
                layout { ForEach(EditStyle.allCases, id: \.self) { choice($0) } }
                Text("This is what opens when you tap a task in your routine.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.soft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle("Editing tasks")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: model.data.editStyle)
    }

    private func choice(_ style: EditStyle) -> some View {
        let on = style == model.data.editStyle, shape = CornerShape(corners.card())
        return Button {
            turns[style, default: 0] += 1
            withAnimation(.smooth(duration: 0.3)) { model.change { $0.editStyle = style } }
        } label: {
            VStack(spacing: 14) {
                EditPicture(style: style, turn: turns[style] ?? 0)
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
        .accessibilityIdentifier("editing \(style.rawValue)")
    }
}

extension EditStyle {
    var title: LocalizedStringKey {
        switch self {
        case .cards: "Cards"
        case .page: "Simple"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .cards: "Slide from task to task"
        case .page: "One page for one task"
        }
    }
}

/// A small phone that shows once how it goes: the cards slide on by one, or a page comes up.
private struct EditPicture: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: EditStyle
    /// Starts it again whenever it changes.
    let turn: Int
    @State private var plays = 0

    private struct Pose { var step = 0.0 }

    private static let size = CGSize(width: 104, height: 132)

    var body: some View {
        Group {
            if reduceMotion || TestSupport.isCalm {
                picture(1)
            } else {
                let wait = turn == 0 ? 0.55 : 0.05
                KeyframeAnimator(initialValue: Pose(), trigger: plays) { picture($0.step) } keyframes: { _ in
                    KeyframeTrack(\.step) {
                        MoveKeyframe(0)
                        LinearKeyframe(0, duration: wait)
                        SpringKeyframe(1, duration: 1, spring: Spring(duration: 0.6, bounce: 0.18))
                    }
                }
                .onAppear { plays += 1 }
                .onChange(of: turn) { plays += 1 }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Palette.quiet)
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.ink.opacity(0.12), lineWidth: 1) }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func picture(_ step: Double) -> some View {
        switch style {
        case .cards:
            ZStack {
                ForEach(0..<4, id: \.self) { index in
                    // The second one is in the middle at first, the third one after that.
                    let away = Double(index) - 1 - step
                    sheet(index)
                        .frame(width: 70, height: 88)
                        .scaleEffect(1 - 0.1 * min(1, abs(away)))
                        .opacity(1 - 0.45 * min(1, abs(away)))
                        .offset(x: away * 74)
                }
            }
        case .page:
            sheet(1).offset(y: (1 - step) * Self.size.height).padding(.top, 14)
        }
    }

    private func sheet(_ index: Int) -> some View {
        VStack(spacing: 7) {
            Circle().fill([Tint.blue, .orange, .green, .pink][index].fill).frame(width: 26, height: 26)
            Capsule().fill(Palette.ink.opacity(0.32)).frame(width: 34, height: 5)
            VStack(spacing: 4) {
                ForEach(0..<2, id: \.self) { _ in Capsule().fill(Palette.ink.opacity(0.12)).frame(height: 8) }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: style == .page ? .top : .center)
        .background(Palette.sheet, in: .rect(cornerRadius: 14, style: .continuous))
    }
}
