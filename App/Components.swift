import SwiftUI
import DawnlineCore

// MARK: Icons

enum Icons {
    /// Shown in the picker before any words are typed.
    static let popular = [
        "drop.fill", "figure.flexibility", "shower.fill", "tshirt.fill", "cup.and.saucer.fill", "fork.knife",
        "bed.double.fill", "sun.max.fill", "book.fill", "pencil", "brain.head.profile.fill", "figure.walk",
        "figure.run", "dumbbell.fill", "pills.fill", "comb.fill", "mouth.fill", "sparkles",
        "pawprint.fill", "leaf.fill", "phone.fill", "envelope.fill", "calendar", "bell.fill",
        "cart.fill", "basket.fill", "bag.fill", "shippingbox.fill", "creditcard.fill", "house.fill",
        "washer.fill", "trash.fill", "wrench.and.screwdriver.fill", "car.fill", "bus.fill", "airplane",
        "briefcase.fill", "graduationcap.fill", "laptopcomputer", "gamecontroller.fill", "music.note", "paintbrush.fill",
        "camera.fill", "gift.fill", "heart.fill", "star.fill", "checklist", "checkmark.circle.fill"
    ]
}

struct Badge: View {
    let symbol: String
    var size: CGFloat = 44
    var scalloped = false
    var fill: Color = Palette.quiet
    var ink: Color = Palette.quietInk

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(ink)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background { ScallopShape(amount: scalloped ? 1 : 0).fill(fill) }
            .animation(.spring(duration: 0.5, bounce: 0.35), value: scalloped)
            .animation(.smooth(duration: 0.3), value: symbol)
            .animation(.smooth(duration: 0.3), value: fill)
            .accessibilityHidden(true)
    }
}

// MARK: Tiles

/// Rows that belong together: large corners outside, small ones between. A ticked row rounds off on its own.
struct TileShape {
    static func make(index: Int, count: Int, single: Bool = false) -> UnevenRoundedRectangle {
        let top: CGFloat = index == 0 || single ? 26 : 8
        let bottom: CGFloat = index == count - 1 || single ? 26 : 8
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
    }
}

extension EnvironmentValues {
    /// Joins a page to the button it grows out of. Nil inside a page, which has no buttons like that.
    @Entry var pageSpace: Namespace.ID?
}

extension View {
    /// The page with this id grows out of here, and goes back in here.
    func opensPage(_ id: String, radius: CGFloat = 26) -> some View { modifier(PageOrigin(id: id, radius: radius)) }

    /// `space` is nil when the page should just slide up.
    @ViewBuilder func growsOutOf(_ id: String, in space: Namespace.ID?) -> some View {
        if let space { navigationTransition(.zoom(sourceID: id, in: space)) } else { self }
    }

    func tile(_ index: Int = 0, of count: Int = 1, single: Bool = false) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.tile, in: TileShape.make(index: index, count: count, single: single))
    }

    func sectionTitle() -> some View {
        font(.title3.weight(.semibold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
    }
}

/// iOS hides what a page grows out of while the page is open, and some versions forget to show it again.
/// So that is a clear copy behind the button, never the button itself.
private struct PageOrigin: ViewModifier {
    @Environment(\.pageSpace) private var space
    let id: String
    let radius: CGFloat

    func body(content: Content) -> some View {
        if let space {
            switch TestSupport.way {
            case "faint": content.background { source(Color.black.opacity(0.01), space) }
            case "solid": content.background { source(RoundedRectangle(cornerRadius: radius).fill(Palette.tile), space) }
            case "itself": source(content, space)
            case "view": content.background { source(EmptyPlatformView(), space) }
            case "front": content.overlay { source(Color.black.opacity(0.01), space).allowsHitTesting(false) }
            default: content.background { source(Color.clear, space) }
            }
        } else {
            content
        }
    }

    private func source(_ view: some View, _ space: Namespace.ID) -> some View {
        view.matchedTransitionSource(id: id, in: space) { $0.background(Palette.tile).clipShape(.rect(cornerRadius: radius)) }
    }
}

private struct EmptyPlatformView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
}

struct TickMark: View {
    let on: Bool
    var body: some View {
        ZStack {
            Circle().strokeBorder(on ? Palette.tick : Palette.quietInk.opacity(0.6), lineWidth: 2)
            Circle().fill(Palette.tick).scaleEffect(on ? 1 : 0.2).opacity(on ? 1 : 0)
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white).opacity(on ? 1 : 0)
        }
        .frame(width: 28, height: 28)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: on)
        .accessibilityHidden(true)
    }
}

/// A number with minus and plus.
struct StepRow: View {
    let title: LocalizedStringKey
    let value: String
    @Binding var amount: Int
    let range: ClosedRange<Int>
    var step = 1

    var body: some View {
        HStack(spacing: 10) {
            Text(title).foregroundStyle(Palette.ink)
            Spacer(minLength: 4)
            Text(value).fontWeight(.semibold).monospacedDigit().foregroundStyle(Palette.ink).contentTransition(.numericText())
            HStack(spacing: 3) {
                half("minus", leading: true) { amount = max(range.lowerBound, amount - step) }.disabled(amount <= range.lowerBound)
                half("plus", leading: false) { amount = min(range.upperBound, amount + step) }.disabled(amount >= range.upperBound)
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .animation(.snappy(duration: 0.2), value: amount)
        .sensoryFeedback(.selection, trigger: amount)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: amount = min(range.upperBound, amount + step)
            case .decrement: amount = max(range.lowerBound, amount - step)
            @unknown default: break
            }
        }
    }

    private func half(_ symbol: String, leading: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.toneInk).frame(width: 44, height: 44)
                .background(Palette.tone, in: UnevenRoundedRectangle(topLeadingRadius: leading ? 22 : 8, bottomLeadingRadius: leading ? 22 : 8,
                                                                    bottomTrailingRadius: leading ? 8 : 22, topTrailingRadius: leading ? 8 : 22))
        }
        .buttonStyle(.press(0.9))
        .buttonRepeatBehavior(.enabled)
    }
}

/// The big badge and name at the top of an editor.
struct EditorHeader: View {
    let symbol: String
    let tint: Tint
    let prompt: LocalizedStringKey
    @Binding var name: String

    var body: some View {
        VStack(spacing: 10) {
            Badge(symbol: symbol, size: 108, scalloped: true, fill: tint.fill, ink: tint.ink)
            TextField(prompt, text: $name, axis: .vertical)
                .font(.title.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(1...3)
                .submitLabel(.done)
                .accessibilityIdentifier("nameField")
                .onChange(of: name) { _, new in
                    if new.contains("\n") { name = new.replacingOccurrences(of: "\n", with: "") }
                }
        }
    }
}

// MARK: Water

enum WaterText {
    static func litres(_ ml: Int) -> String {
        (Double(ml) / 1000).formatted(.number.precision(.fractionLength(1...2)))
    }
}

/// One drop per bottle. Tapping a drop sets the count; tapping the last full one takes it back.
struct WaterDrops: View {
    @Environment(AppModel.self) private var model
    let bottleML: Int
    let goal: Int

    var body: some View {
        let ml = model.waterToday
        let had = ml / max(1, bottleML)
        VStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(stride(from: 0, to: max(1, goal), by: 6)), id: \.self) { start in
                    HStack(spacing: 4) {
                        ForEach(start..<min(start + 6, max(1, goal)), id: \.self) { index in drop(index, had: had) }
                    }
                }
            }
            Text("\(WaterText.litres(ml)) of \(WaterText.litres(goal * bottleML)) L today")
                .font(.callout)
                .foregroundStyle(Palette.soft)
                .contentTransition(.numericText())
        }
        .animation(.spring(duration: 0.35, bounce: 0.45), value: ml)
        .sensoryFeedback(.increase, trigger: ml)
    }

    private func drop(_ index: Int, had: Int) -> some View {
        let full = index < had
        return Button { model.setWater(ml: (had == index + 1 ? index : index + 1) * bottleML) } label: {
            Image(systemName: "drop.fill")
                .font(.system(size: 30))
                .foregroundStyle(full ? Palette.water : Palette.waterEmpty)
                .scaleEffect(full ? 1 : 0.88)
                .frame(width: 46, height: 48)
                .contentShape(.rect)
        }
        .buttonStyle(.press(0.8))
        .accessibilityLabel("Bottle \(index + 1) of \(goal)")
        .accessibilityAddTraits(full ? .isSelected : [])
    }
}

// MARK: Bottom bar

struct BottomBar: View {
    @Environment(AppModel.self) private var model
    @Namespace private var space

    var body: some View {
        HStack {
            HStack(spacing: 0) {
                item(.routine, "Routine", "sun.horizon.fill")
                item(.todo, "To-do", "checklist")
            }
            .padding(4)
            .glassEffect(.regular.interactive(), in: .capsule)
            Spacer(minLength: 8)
            BinButton()
            Spacer(minLength: 8)
            Button { model.sheet = model.page == .routine ? .newTask : .newTodo(folder: nil) } label: {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Palette.addInk)
                    .frame(width: 62, height: 62)
                    .background(Palette.add, in: .rect(cornerRadius: 22))
                    .shadow(color: Palette.line.opacity(0.28), radius: 12, y: 6)
                    // A tap on a corner would otherwise reach what scrolls behind it.
                    .contentShape(.rect)
            }
            .buttonStyle(.press(0.9))
            .opensPage(model.page == .routine ? "newTask" : "newTodo", radius: 22)
            .accessibilityLabel(model.page == .routine ? "Add a task" : "Add a to-do")
            .accessibilityIdentifier("addButton")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func item(_ page: AppModel.Page, _ title: LocalizedStringKey, _ symbol: String) -> some View {
        let on = model.page == page
        return Button {
            // Without a bounce: the page behind it slides along, and must not show an edge.
            withAnimation(.smooth(duration: 0.4)) { model.page = page }
        } label: {
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium)).frame(height: 24)
                Text(title).font(.caption2.weight(.semibold))
            }
            .foregroundStyle(on ? Palette.toneInk : Palette.ink)
            .frame(width: 94, height: 52)
            .background { if on { Capsule().fill(Palette.tone).matchedGeometryEffect(id: "tab", in: space) } }
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: on)
    }
}

/// A switch that has to wait for iOS, such as for a permission. It stays where it was put until the answer is there.
struct WaitingToggle: View {
    let title: LocalizedStringKey
    let isOn: Bool
    let set: @MainActor (Bool) async -> Void
    @State private var wanted: Bool?

    init(_ title: LocalizedStringKey, isOn: Bool, set: @escaping @MainActor (Bool) async -> Void) {
        self.title = title
        self.isOn = isOn
        self.set = set
    }

    var body: some View {
        Toggle(title, isOn: Binding(get: { wanted ?? isOn }, set: { new in
            wanted = new
            Task {
                await set(new)
                withAnimation(.smooth) { wanted = nil }
            }
        }))
    }
}

/// The six colours as badges to choose from.
struct TintPicker: View {
    @Binding var tint: Tint

    var body: some View {
        HStack {
            ForEach(Tint.allCases, id: \.self) { option in
                Button { tint = option } label: {
                    ScallopShape(amount: option == tint ? 1 : 0).fill(option.ink).frame(width: 32, height: 32)
                        .overlay { if option == tint { Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(option.fill) } }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(.rect)
                }
                .buttonStyle(.press(0.85))
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(option == tint ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .tile()
        .animation(.spring(duration: 0.35, bounce: 0.3), value: tint)
        .sensoryFeedback(.selection, trigger: tint)
    }
}

/// A task of a routine that is only looked at, such as one in a pack.
struct TaskPreview: View {
    let name: String
    let symbol: String
    let minutes: Int
    var isWater = false
    var detail: String?

    var body: some View {
        HStack(spacing: 14) {
            let tint: Tint = isWater ? .blue : .orange
            Badge(symbol: symbol, fill: tint.fill, ink: tint.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(Palette.soft) }
            }
            Spacer(minLength: 8)
            Text("\(minutes) min").foregroundStyle(Palette.soft).monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The page colour with a little dawn at the top.
    func dawnPage() -> some View {
        background {
            Palette.page
                .overlay(alignment: .top) { LinearGradient(colors: [Palette.dawnTop, Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 360) }
                .ignoresSafeArea()
        }
    }
}
