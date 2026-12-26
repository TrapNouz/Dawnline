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
    @Environment(\.corners) private var corners
    let symbol: String
    var size: CGFloat = 44
    var scalloped = false
    /// A list has corners where a task is round, so that nobody takes one for the other.
    var isSquare = false
    /// The one that was picked among others. In Lines it is filled, because there every badge has the same colours.
    var isChosen = false
    var fill: Color = Palette.quiet
    var ink: Color = Palette.quietInk

    var body: some View {
        if Appearance.shared.isInk { plain } else { coloured }
    }

    /// Ink has thin symbols in its one colour. Small ones lie on a round ground.
    private var plain: some View {
        Image(systemName: InkSymbol.outline(symbol))
            .font(.system(size: size * (size > 60 ? 0.6 : 0.42), weight: size > 60 ? .thin : .light))
            .foregroundStyle(isChosen ? Palette.onTick : Palette.tick)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background { if size <= 60 { if isSquare { CornerShape(corners.box(Double(size) * 0.9)).fill(Palette.quiet).padding(size * 0.05) } else { Circle().fill(isChosen ? Palette.tick : Palette.quiet).padding(size * 0.05) } } }
            .animation(.smooth(duration: 0.3), value: symbol)
            .accessibilityHidden(true)
    }

    private var coloured: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(ink)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background { if isSquare { CornerShape(corners.box(Double(size))).fill(fill) } else { ScallopShape(amount: scalloped ? 1 : 0).fill(fill) } }
            .animation(.spring(duration: 0.5, bounce: 0.35), value: scalloped)
            .animation(.smooth(duration: 0.3), value: symbol)
            .animation(.smooth(duration: 0.3), value: fill)
            .accessibilityHidden(true)
    }
}

// MARK: Pages that grow out of a button

extension EnvironmentValues {
    /// Joins a page to the button it grows out of. Nil inside a page, which has no buttons like that.
    @Entry var pageSpace: Namespace.ID?
}

extension View {
    /// The page with this id grows out of here, and goes back in here. `fill` is the button's own colour, if it isn't see-through.
    /// Without a radius it has the corners of a card.
    func opensPage(_ id: String, radius: CGFloat? = nil, fill: Color = .clear) -> some View { modifier(PageOrigin(id: id, radius: radius, fill: fill)) }

    /// `space` is nil when the page should just slide up.
    @ViewBuilder func growsOutOf(_ id: String, in space: Namespace.ID?) -> some View {
        if let space { navigationTransition(.zoom(sourceID: id, in: space)) } else { self }
    }

    func sectionTitle() -> some View {
        font(.title3.weight(.semibold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
    }
}

/// iOS hides what a page grows out of while the page is open, and some versions forget to show it again.
/// So that is a copy behind the button, never the button itself.
private struct PageOrigin: ViewModifier {
    @Environment(\.pageSpace) private var space
    @Environment(\.corners) private var corners
    @Environment(\.cardGround) private var ground
    let id: String
    let radius: CGFloat?
    let fill: Color

    func body(content: Content) -> some View {
        content.background {
            if let space {
                // Not quite clear: iOS doesn't find an empty view, and lets the page grow out of the middle of the screen.
                // In the colour of the page, so that nothing of it shows.
                let radius = radius ?? CGFloat(corners.card().radiusBehind), fill = Palette.card(fill, on: ground)
                Palette.page.opacity(0.01).matchedTransitionSource(id: id, in: space) { $0.background(fill).clipShape(.rect(cornerRadius: radius)) }
            }
        }
    }
}

struct TickMark: View {
    let on: Bool
    var body: some View {
        ZStack {
            Circle().strokeBorder(on ? Palette.tick : Palette.quietInk.opacity(Appearance.shared.isInk ? 1 : 0.6), lineWidth: Appearance.shared.isInk ? 1.5 : 2)
            Circle().fill(Palette.tick).scaleEffect(on ? 1 : 0.2).opacity(on ? 1 : 0)
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.onTick).opacity(on ? 1 : 0)
        }
        .frame(width: 28, height: 28)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: on)
        .accessibilityHidden(true)
    }
}

/// The tick of an item on a list. It has corners and the colour of its list, while the one of a task is round.
struct BoxTick: View {
    @Environment(\.corners) private var corners
    let on: Bool
    let tint: Tint

    var body: some View {
        let box = CornerShape(corners.box(24))
        ZStack {
            box.strokeBorder(on ? tint.ink : Palette.quietInk.opacity(Appearance.shared.isInk ? 1 : 0.6), lineWidth: Appearance.shared.isInk ? 1.5 : 2)
            box.fill(tint.ink).scaleEffect(on ? 1 : 0.2).opacity(on ? 1 : 0)
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Appearance.shared.isInk ? Palette.onTick : tint.fill).opacity(on ? 1 : 0)
        }
        .frame(width: 24, height: 24)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: on)
        .accessibilityHidden(true)
    }
}

/// The top of a folder or a list. A tap opens and closes it, and the dots hold everything else.
struct CardHeader<Detail: View, Options: View>: View {
    /// "folder" or "list".
    let kind: String
    let name: String
    /// What VoiceOver says about it.
    let state: String
    let badge: Badge
    let font: Font
    let isOpen: Bool
    let toggle: () -> Void
    @ViewBuilder let detail: Detail
    @ViewBuilder let options: Options

    var body: some View {
        // The names below each other begin at the same place, whatever the size of the icon.
        HStack(spacing: 0) {
            Button { withAnimation(.spring(duration: 0.45, bounce: 0.18)) { toggle() } } label: {
                HStack(spacing: 36 - badge.size / 2) {
                    badge
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(font).foregroundStyle(Palette.ink)
                        detail
                    }
                    // Large text takes as many lines as it needs.
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Palette.quietInk)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                }
                .multilineTextAlignment(.leading)
                .contentShape(.rect)
            }
            .buttonStyle(.press(0.98))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityValue("\(state), \(isOpen ? "open" : "closed")")
            .accessibilityHint(isOpen ? "Closes the \(kind)" : "Opens the \(kind)")
            .accessibilityAddTraits([.isButton, .isHeader])
            .accessibilityIdentifier("\(kind) \(name)")
            options
        }
        .padding(.leading, 36 - badge.size / 2)
        .padding(.trailing, 6)
    }
}

/// A small button on a card.
struct CardChip: View {
    @Environment(\.corners) private var corners
    @Environment(\.cardGround) private var ground
    let title: LocalizedStringKey
    var symbol: String?
    /// As wide as there is room, where several of them share a row.
    var fills = false
    /// For the last of a row, which opens the rest.
    var isQuiet = false
    /// The page that grows out of it.
    var page: String?

    var body: some View {
        let shape = corners.button(height: 38)
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.footnote.weight(.bold)) }
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(isQuiet ? Palette.soft : Palette.tick)
        .padding(.leading, fills ? 4 : 13)
        .padding(.trailing, fills ? 4 : 16)
        .frame(maxWidth: fills ? .infinity : nil, minHeight: 38)
        .background(Palette.card(Palette.quiet, on: ground), in: CornerShape(shape))
        .background { if let page { Color.clear.opensPage(page, radius: CGFloat(shape.radiusBehind), fill: Palette.quiet) } }
        // As high as a finger needs.
        .padding(.vertical, 3)
        .contentShape(.rect)
    }
}

/// Something to set up, with the page or the settings for it behind it.
struct HintCard: View {
    let title: String
    let text: String
    var fill = Palette.card
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Badge(symbol: "bell.fill", fill: Tint.orange.fill, ink: Tint.orange.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    Text(text).font(.subheadline).foregroundStyle(Palette.soft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .onCard(fill)
        }
        .buttonStyle(.press)
    }
}

/// Opens the options of a folder or a list.
struct OptionsDots: View {
    var body: some View {
        Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Palette.quietInk).dynamicTypeSize(...DynamicTypeSize.xxLarge).frame(width: 48, height: 52).contentShape(.rect)
    }
}

/// A number with minus and plus.
struct StepRow: View {
    @Environment(\.corners) private var corners
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: LocalizedStringKey
    let value: String
    @Binding var amount: Int
    let range: ClosedRange<Int>
    var step = 1
    /// Takes the place of the title where a long value leaves no room for it.
    var short: LocalizedStringKey?

    var body: some View {
        // Very large text needs a line of its own.
        let isLarge = typeSize.isAccessibilitySize, layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            // On a narrow card with a long number it gets a little smaller, and stays on one line.
            if let short, !isLarge {
                ViewThatFits(in: .horizontal) {
                    Text(title)
                    Text(short)
                }
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
            } else {
                Text(title).foregroundStyle(Palette.ink).lineLimit(isLarge ? nil : 1).minimumScaleFactor(0.8)
            }
            if !isLarge { Spacer(minLength: 0) }
            HStack(spacing: 10) {
                Text(value).fontWeight(.semibold).monospacedDigit().foregroundStyle(Palette.ink).contentTransition(.numericText()).fixedSize()
                if isLarge { Spacer(minLength: 0) }
                HStack(spacing: 3) {
                    half("minus", isFirst: true) { amount = max(range.lowerBound, amount - step) }.disabled(amount <= range.lowerBound)
                    half("plus", isFirst: false) { amount = min(range.upperBound, amount + step) }.disabled(amount >= range.upperBound)
                }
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

    private func half(_ symbol: String, isFirst: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.toneInk).frame(width: 44, height: 44)
                .background(Palette.tone, in: CornerShape(corners.half(isFirst: isFirst, height: 44)))
        }
        .buttonStyle(.press(0.9))
        .buttonRepeatBehavior(.enabled)
    }
}

/// How long a task takes: a minute more or less, a time of one's own down to the second, or the time it takes right now.
struct LengthRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// In seconds.
    @Binding var length: Int
    /// Since when its time is being taken. Without it, there is no button for that.
    var since: Binding<Date?>?
    @State private var isExact = false

    var body: some View {
        ZStack(alignment: .top) {
            if let since, let start = since.wrappedValue {
                ClockHere(start: start) { seconds in
                    // After a few seconds it was a slip.
                    withAnimation(.smooth(duration: 0.35)) {
                        if let seconds, seconds >= RoutineTask.shortest { length = seconds }
                        since.wrappedValue = nil
                    }
                }
                .transition(.swap(reduceMotion))
            } else {
                choice.transition(.swap(reduceMotion))
            }
        }
        .animation(.smooth(duration: 0.35), value: isExact)
    }

    /// It is still open from the name, and would lie over the wheels.
    private func closeKeyboard() { for scene in UIApplication.shared.connectedScenes { (scene as? UIWindowScene)?.keyWindow?.endEditing(true) } }

    private var choice: some View {
        VStack(spacing: 0) {
            StepRow(title: "Time to finish", value: RunSettings.text(length),
                    amount: Binding(get: { length }, set: { length = RoutineTask.wholeMinute(from: length, up: $0 > length) }), range: 60...RoutineTask.longest, step: 60, short: "Time")
            HStack(spacing: 6) {
                Button {
                    closeKeyboard()
                    isExact.toggle()
                } label: { LengthFace(text: "Custom time", on: isExact) }
                    .buttonStyle(.press(0.94))
                    .accessibilityAddTraits(isExact ? .isSelected : [])
                    .accessibilityIdentifier("customTime")
                if let since {
                    Button {
                        closeKeyboard()
                        withAnimation(.smooth(duration: 0.35)) { since.wrappedValue = .now }
                    } label: { LengthFace(text: "Track it now", on: false, symbol: "stopwatch") }
                        .buttonStyle(.press(0.94))
                        .accessibilityIdentifier("trackNow")
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
            if isExact { TimeWheels(length: $length).padding(.bottom, 10).transition(.settle(reduceMotion)) }
        }
    }
}

/// Minutes and seconds side by side, like in Apple's timer.
struct TimeWheels: View {
    /// In seconds.
    @Binding var length: Int
    var longest = RoutineTask.longest

    var body: some View {
        HStack(spacing: 0) {
            wheel("Minutes", of: 0...longest / 60, "min", Binding(get: { length / 60 }, set: { length = RoutineTask.length(minutes: $0, seconds: length % 60, upTo: longest) }))
            wheel("Seconds", of: 0...59, "sec", Binding(get: { length % 60 }, set: { length = RoutineTask.length(minutes: length / 60, seconds: $0, upTo: longest) }))
        }
        .padding(.horizontal, 10)
        .sensoryFeedback(.selection, trigger: length)
    }

    private func wheel(_ title: LocalizedStringKey, of range: ClosedRange<Int>, _ unit: String, _ value: Binding<Int>) -> some View {
        Picker(title, selection: value) {
            ForEach(range, id: \.self) { Text("\($0) \(unit)").monospacedDigit().tag($0) }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .frame(maxWidth: .infinity)
        .frame(height: 132)
        .clipped()
    }
}

/// Takes the time of a task that is just being made. Ends with the seconds it took, or with nil.
private struct ClockHere: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let start: Date
    let end: (Int?) -> Void

    private func seconds(at now: Date) -> Int { TimeTrack(task: UUID(), start: start).seconds(at: now) }

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                TimelineView(.periodic(from: start, by: 1)) { now in
                    let seconds = seconds(at: now.date)
                    BigNumber(text: QuickTask.clock(Double(seconds)), size: 72, countsDown: false)
                        .animation(reduceMotion || TestSupport.isCalm ? nil : .snappy(duration: 0.3), value: seconds)
                        .accessibilityLabel(Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))
                        .accessibilityAddTraits(.updatesFrequently)
                        .accessibilityIdentifier("trackClock")
                }
                Text("Your time is running").font(.subheadline).foregroundStyle(Palette.soft)
            }
            HStack(spacing: 8) {
                Button("Cancel") { end(nil) }.buttonStyle(MorphButtonStyle(kind: .tonal, height: 54)).accessibilityIdentifier("cancelTrack")
                Button { end(seconds(at: .now)) } label: { Label("Done", systemImage: "checkmark") }.buttonStyle(MorphButtonStyle(height: 54)).accessibilityIdentifier("finishTrack")
            }
            Text("Save the task whenever you like. The time goes on.").font(.footnote).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .sensoryFeedback(.impact(weight: .medium), trigger: start)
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

/// The water of the day in one row, or with the drops below it where they don't fit beside the text.
struct WaterCard: View {
    let bottleML: Int
    let goal: Int

    var body: some View {
        let drops = WaterDrops(bottleML: bottleML, goal: goal, isRow: true)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                title
                Spacer(minLength: 0)
                drops
            }
            VStack(alignment: .leading, spacing: 2) {
                title
                drops.padding(.leading, -8)
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onCard()
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Water").font(.body.weight(.medium)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            WaterAmount(bottleML: bottleML, goal: goal).font(.subheadline)
        }
        .fixedSize()
    }
}

private struct WaterAmount: View {
    @Environment(AppModel.self) private var model
    let bottleML: Int
    let goal: Int

    var body: some View {
        Text("\(WaterText.litres(model.waterToday)) of \(WaterText.litres(goal * bottleML)) L today")
            .foregroundStyle(Palette.soft)
            .contentTransition(.numericText())
            .animation(.smooth(duration: 0.35), value: model.waterToday)
    }
}

/// One drop per bottle. Tapping a drop sets the count; tapping the last full one takes it back.
struct WaterDrops: View {
    @Environment(AppModel.self) private var model
    let bottleML: Int
    let goal: Int
    /// Smaller, and without the amount, which then stands beside it.
    var isRow = false

    var body: some View {
        let ml = model.waterToday
        let had = ml / max(1, bottleML)
        VStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(stride(from: 0, to: max(1, goal), by: 6)), id: \.self) { start in
                    HStack(spacing: isRow ? 0 : 4) {
                        ForEach(start..<min(start + 6, max(1, goal)), id: \.self) { index in drop(index, had: had) }
                    }
                }
            }
            if !isRow { WaterAmount(bottleML: bottleML, goal: goal).font(.callout) }
        }
        .animation(.spring(duration: 0.35, bounce: 0.45), value: ml)
        .sensoryFeedback(.increase, trigger: ml)
    }

    private func drop(_ index: Int, had: Int) -> some View {
        let full = index < had
        return Button { model.setWater(ml: (had == index + 1 ? index : index + 1) * bottleML) } label: {
            Image(systemName: "drop.fill")
                .font(.system(size: isRow ? 25 : 30))
                .foregroundStyle(full ? Palette.water : Palette.waterEmpty)
                .scaleEffect(full ? 1 : 0.88)
                .frame(width: isRow ? 44 : 46, height: isRow ? 44 : 48)
                .contentShape(.rect)
        }
        .buttonStyle(.press(0.8))
        .accessibilityLabel("Bottle \(index + 1) of \(goal)")
        .accessibilityAddTraits(full ? .isSelected : [])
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

/// The six colours as badges to choose from. They are real ones in Lines as well, for the other themes.
struct TintPicker: View {
    @Binding var tint: Tint

    var body: some View {
        HStack {
            ForEach(Tint.allCases, id: \.self) { option in
                Button { tint = option } label: {
                    ScallopShape(amount: option == tint ? 1 : 0).fill(option.colour).frame(width: 32, height: 32)
                        .overlay { if option == tint { Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Appearance.shared.isInk ? Palette.page : option.fill) } }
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

/// At the end of the row of a task.
struct LengthText: View {
    /// In seconds.
    let length: Int
    // A tracked time is longer. It stays on its line, and the name beside it takes another one if it has to.
    var body: some View { Text(RunSettings.text(length)).foregroundStyle(Palette.soft).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).layoutPriority(1) }
}

/// A task of a routine that is only looked at, such as one in a pack.
struct TaskPreview: View {
    let name: String
    let symbol: String
    /// In seconds.
    let length: Int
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
            LengthText(length: length)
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
