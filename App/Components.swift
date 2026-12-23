import SwiftUI
import DawnlineCore

// MARK: Icons

enum Icons {
    static let all = [
        "drop.fill", "figure.flexibility", "shower.fill", "tshirt.fill", "cup.and.saucer.fill", "fork.knife",
        "bed.double.fill", "sun.max.fill", "book.fill", "pencil", "brain.head.profile", "figure.walk",
        "figure.run", "dumbbell.fill", "pills.fill", "comb.fill", "mouth.fill", "sparkles",
        "pawprint.fill", "leaf.fill", "phone.fill", "envelope.fill", "calendar", "bell.fill",
        "cart.fill", "basket.fill", "bag.fill", "shippingbox.fill", "creditcard.fill", "house.fill",
        "washer.fill", "trash.fill", "wrench.and.screwdriver.fill", "car.fill", "bus.fill", "airplane",
        "briefcase.fill", "graduationcap.fill", "laptopcomputer", "gamecontroller.fill", "music.note", "paintbrush.fill",
        "camera.fill", "gift.fill", "heart.fill", "star.fill", "checklist", "checkmark.circle.fill"
    ]

    /// What VoiceOver reads: "cup.and.saucer.fill" becomes "cup and saucer".
    static func label(_ symbol: String) -> String {
        symbol.replacingOccurrences(of: ".fill", with: "").replacingOccurrences(of: ".", with: " ")
    }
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
            .accessibilityHidden(true)
    }
}

struct IconPicker: View {
    @Binding var symbol: String

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal) {
                LazyHGrid(rows: [GridItem(.fixed(50), spacing: 6), GridItem(.fixed(50))], spacing: 6) {
                    ForEach(Icons.all, id: \.self) { icon in
                        let chosen = icon == symbol
                        Button { symbol = icon } label: {
                            Badge(symbol: icon, size: 50, scalloped: chosen, fill: chosen ? Palette.ink : .clear, ink: chosen ? Palette.onInk : Palette.quietInk)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Icon: \(Icons.label(icon))")
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                        .id(icon)
                    }
                }
                .padding(.horizontal, 12)
            }
            .scrollIndicators(.hidden)
            .frame(height: 106)
            .padding(.vertical, 10)
            .background(Palette.tile, in: .rect(cornerRadius: 26))
            .clipShape(.rect(cornerRadius: 26))
            .onAppear { scroller.scrollTo(symbol, anchor: .center) }
        }
        .sensoryFeedback(.selection, trigger: symbol)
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

extension View {
    func tile(_ index: Int = 0, of count: Int = 1, single: Bool = false) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.tile, in: TileShape.make(index: index, count: count, single: single))
    }

    func sectionTitle() -> some View {
        font(.title3.weight(.semibold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
    }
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
        .buttonStyle(.plain)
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
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(46), spacing: 4), count: min(6, max(1, goal))), spacing: 0) {
                ForEach(0..<max(1, goal), id: \.self) { index in
                    let full = index < had
                    Button { model.setWater(ml: (had == index + 1 ? index : index + 1) * bottleML) } label: {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(full ? Palette.water : Palette.waterEmpty)
                            .scaleEffect(full ? 1 : 0.88)
                            .frame(width: 46, height: 48)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Bottle \(index + 1) of \(goal)")
                    .accessibilityAddTraits(full ? .isSelected : [])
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
            Spacer()
            Button { model.sheet = model.page == .routine ? .newTask : .newTodo } label: {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Palette.addInk)
                    .frame(width: 62, height: 62)
                    .background(Palette.add, in: .rect(cornerRadius: 22))
                    .shadow(color: Palette.line.opacity(0.28), radius: 12, y: 6)
            }
            .buttonStyle(.plain)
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
            withAnimation(.spring(duration: 0.4, bounce: 0.25)) { model.page = page }
        } label: {
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium)).frame(height: 24)
                Text(title).font(.caption2.weight(.semibold))
            }
            .foregroundStyle(on ? Palette.toneInk : Palette.ink)
            .frame(width: 104, height: 52)
            .background { if on { Capsule().fill(Palette.tone).matchedGeometryEffect(id: "tab", in: space) } }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: on)
    }
}
