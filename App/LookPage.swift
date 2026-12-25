import SwiftUI
import DawnlineCore

/// Lets someone choose how the app shows what is done, as light that comes up or as before, and how clear its glass is.
struct LookPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Counts up when a look is chosen, so that it moves again.
    @State private var turns: [Look: Int] = [:]

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(spacing: 14))
        ScrollView {
            VStack(spacing: 20) {
                layout { ForEach(Look.allCases, id: \.self) { choice($0) } }
                Text(typeSize.isAccessibilitySize ? "Your text is very large, so the pages keep the classic look. They have to scroll." :
                        "With the dawn line, what lies ahead is night and what is done is day. A routine in the evening gets darker instead, until you sleep.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.soft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                GlassChoice().padding(.top, 6)
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle("Light and glass")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: model.data.look)
    }

    private func choice(_ look: Look) -> some View {
        let on = look == model.data.look, shape = CornerShape(corners.card())
        return Button {
            turns[look, default: 0] += 1
            withAnimation(.smooth(duration: 0.3)) { model.change { $0.look = look } }
        } label: {
            VStack(spacing: 14) {
                LookPicture(look: look, turn: turns[look] ?? 0)
                VStack(spacing: 2) {
                    HStack(spacing: 6) {
                        Text(look.title).font(.body.weight(on ? .semibold : .medium)).foregroundStyle(Palette.ink)
                        if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.tick).transition(.scale.combined(with: .opacity)) }
                    }
                    Text(look.detail).font(.footnote).foregroundStyle(Palette.soft).lineLimit(1).minimumScaleFactor(0.8)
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
        .accessibilityLabel(look.title)
        .accessibilityHint(look.detail)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("look \(look.rawValue)")
    }
}

extension Look {
    var title: LocalizedStringKey {
        switch self {
        case .dawn: "Dawn line"
        case .classic: "Classic"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .dawn: "Night turns into day"
        case .classic: "One look all along"
        }
    }
}

/// A small phone that shows once how it goes: the light climbs, or the sun crosses the sky.
private struct LookPicture: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let look: Look
    /// Starts it again whenever it changes.
    let turn: Int
    @State private var plays = 0

    private struct Pose { var step = 0.0 }

    var body: some View {
        Group {
            if reduceMotion || TestSupport.isCalm {
                picture(0.55)
            } else {
                let wait = turn == 0 ? 0.5 : 0.05
                KeyframeAnimator(initialValue: Pose(), trigger: plays) { picture($0.step) } keyframes: { _ in
                    KeyframeTrack(\.step) {
                        MoveKeyframe(0)
                        LinearKeyframe(0, duration: wait)
                        CubicKeyframe(0.55, duration: 1.8)
                    }
                }
                .onAppear { plays += 1 }
                .onChange(of: turn) { plays += 1 }
            }
        }
        .frame(width: 104, height: 132)
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.ink.opacity(0.12), lineWidth: 1) }
        .accessibilityHidden(true)
    }

    /// `step` is how much is done.
    private func picture(_ step: Double) -> some View {
        Canvas { context, size in
            let width = Double(size.width), height = Double(size.height), all = Path(CGRect(origin: .zero, size: size)), end = CGPoint(x: 0, y: size.height)
            switch look {
            case .dawn:
                let arc = DawnArc(width: width), top = height * (0.86 - 0.62 * step), sky = arc.side(top: top, isBelow: false, height: height), sun = Spot(width * (0.2 + 0.7 * step), 0)
                context.fill(all, with: .linearGradient(Gradient(stops: DawnColors.night), startPoint: .zero, endPoint: end))
                context.paintStars(on: size, seconds: 0) { x, y in (x + y * 7).truncatingRemainder(dividingBy: 5) < 1.2 ? 0.8 : 0 }
                var light = context
                light.clip(to: sky)
                light.fill(sky, with: .radialGradient(Gradient(stops: DawnColors.air(0.9)), center: CGPoint(x: width / 2, y: top + arc.radius), startRadius: arc.radius, endRadius: arc.radius + 62))
                let spot = Spot(sun.x, arc.y(at: sun.x, top: top) - 1.5)
                light.paintGlow(0xFFD9A0, at: spot, radius: 46, opacity: 0.8)
                light.paintSun(at: spot, radius: 7)
                context.fill(arc.side(top: top, isBelow: true, height: height), with: .linearGradient(Gradient(stops: DawnColors.day), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + 70)))
                context.paintLine(arc, top: top, sun: sun.x, up: 1, flash: -0.35)
            case .classic:
                let colours = Sky.Phase.morning.colors
                context.fill(all, with: .linearGradient(Gradient(colors: colours), startPoint: .zero, endPoint: end))
                let x = width * (0.2 + 0.6 * step), ground = height * 0.66
                context.paintGlow(0xFFE2B0, at: Spot(x, ground - 26 * sin(.pi * (0.1 + 0.8 * step))), radius: 40, opacity: 0.8)
                context.paintSun(at: Spot(x, ground - 26 * sin(.pi * (0.1 + 0.8 * step))), radius: 9)
                context.fill(DawnArc(width: width).side(top: ground, isBelow: true, height: height), with: .color(Palette.ground))
            }
        }
    }
}
