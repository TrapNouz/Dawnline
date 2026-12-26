import SwiftUI
import DawnlineCore

extension EnvironmentValues {
    /// How clear or dark the glass is.
    @Entry var glassTone = GlassTone.neutral
}

extension View {
    /// The glass of the app's own bars and buttons, as clear or as dark as the person likes it. `reacts` is for what can be tapped.
    func onGlass(in shape: some Shape, reacts: Bool = true) -> some View { modifier(OnGlass(shape: shape, reacts: reacts)) }
}

private struct OnGlass<S: Shape>: ViewModifier {
    @Environment(\.glassTone) private var tone
    @Environment(\.colorScheme) private var scheme
    let shape: S
    let reacts: Bool

    @ViewBuilder func body(content: Content) -> some View {
        // Ink has no glass. A thin line around it is enough, and nothing of the page shows through.
        if Appearance.shared.isInk {
            content.background(Palette.page, in: shape).overlay { shape.stroke(Palette.ink.opacity(0.3), lineWidth: 1).allowsHitTesting(false) }
        } else {
            onGlass(content)
        }
    }

    private func onGlass(_ content: Content) -> some View {
        content
            .glassEffect(glass, in: shape)
            // Dark glass has no bright rim of its own, and would melt into a dark page.
            .overlay { shape.stroke(Color.white.opacity(tone.isDark ? 0.14 : 0), lineWidth: 1).allowsHitTesting(false) }
            // On dark glass everything has the colours of a dark iPhone.
            .environment(\.colorScheme, tone.isDark ? .dark : scheme)
    }

    private var glass: Glass {
        let glass = tone.isClear ? Glass.clear : .regular
        guard tone.shade > 0 else { return glass.interactive(reacts) }
        return glass.tint((tone.isClear && scheme == .light ? Color.white : .black).opacity(tone.shade)).interactive(reacts)
    }
}

/// Lets someone choose how clear the glass is. What is behind it moves along, so that the difference shows.
struct GlassChoice: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @State private var level = 0.0

    private var tone: GlassTone { GlassTone(level) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Glass").sectionTitle().padding(.leading, 16)
            VStack(spacing: 14) {
                picture
                Slider(value: $level, in: -1...1, neutralValue: 0) { Text("Glass") } onEditingChanged: { isSliding in
                    if !isSliding { keep(level) }
                }
                .tint(Palette.tick)
                .accessibilityValue(value)
                .accessibilityIdentifier("glass")
                .padding(.horizontal, 4)
                HStack {
                    stop("Clear", at: -1).frame(maxWidth: .infinity, alignment: .leading)
                    stop("Neutral", at: 0)
                    stop("Dark", at: 1).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(14)
            .onCard(Palette.tile)
            Text("For the tab bar and the round buttons. Neutral follows the setting of your iPhone.")
                .font(.subheadline)
                .foregroundStyle(Palette.soft)
                .padding(.horizontal, 16)
        }
        .onAppear { level = model.data.glass }
        // Felt where it turns from one kind of glass to the other, and at both ends.
        .sensoryFeedback(.selection, trigger: [tone.isNeutral, tone.isClear, tone.isDark, abs(tone.level) == 1])
    }

    private var value: Text { tone.isNeutral ? Text("Neutral") : tone.isClear ? Text("\(tone.percent)% clearer") : Text("\(tone.percent)% darker") }

    private func keep(_ new: Double) {
        let level = GlassTone(new).level
        withAnimation(.smooth(duration: 0.25)) { self.level = level }
        model.change { $0.glass = level }
    }

    private func stop(_ title: LocalizedStringKey, at place: Double) -> some View {
        let on = tone.level == place
        return Button { keep(place) } label: {
            Text(title).font(.subheadline.weight(on ? .semibold : .regular)).foregroundStyle(on ? Palette.ink : Palette.soft).padding(.vertical, 6).padding(.horizontal, 4).contentShape(.rect)
        }
        .buttonStyle(.press(0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("glass \(place)")
    }

    /// The start page in small. The sun moves along with the slider, behind the glass.
    private var picture: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 66)
            HorizonView(progress: 0.5 + 0.36 * level)
            Palette.ground.frame(height: 14)
        }
        .background { SkyView(phase: .morning) }
        .overlay {
            HStack(spacing: 14) {
                HStack(spacing: 21) {
                    Image(systemName: "sun.horizon.fill")
                    Image(systemName: "checklist")
                    Image(systemName: QuickTask.symbol)
                    CometGlyph().stroke(style: StrokeStyle(lineWidth: 2.2, lineCap: .round)).frame(width: 24, height: 21)
                }
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 22)
                .frame(height: 60)
                .onGlass(in: .capsule, reacts: false)
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 60, height: 60)
                    .onGlass(in: .circle, reacts: false)
            }
            .environment(\.glassTone, tone)
            .animation(.smooth(duration: 0.25), value: tone.isDark)
        }
        .clipShape(CornerShape(corners.card()))
        .accessibilityHidden(true)
    }
}
