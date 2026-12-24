import SwiftUI
import DawnlineCore

/// A routine in the order it runs, with the cooldowns between its tasks. A tap on either changes it.
struct RoutineFlow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tasks: [RoutineTask]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                VStack(spacing: 0) {
                    Button { model.sheet = .editTask(task) } label: {
                        HStack(spacing: 14) {
                            Badge(symbol: task.symbol, fill: task.tint.fill, ink: task.tint.ink)
                            Text(task.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Text("\(task.minutes) min").foregroundStyle(Palette.soft).monospacedDigit()
                        }
                        .padding(.leading, FlowGap.start)
                        .padding(.trailing, 18)
                        .padding(.vertical, 9)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.press(0.98))
                    .flowTile(FlowPlace(index, in: tasks, model.data), fill: Palette.card)
                    .opensPage(task.id.uuidString, fill: Palette.card)
                    if index < tasks.count - 1 { FlowGap(task: task, look: .quiet) }
                }
                .transition(.settle(reduceMotion))
            }
        }
        .padding(.vertical, corners.joinsRows ? 5 : 0)
        .background { if corners.joinsRows { CornerShape(corners.card()).fill(Palette.card) } }
    }
}

/// Where a task stands between the cooldowns. A cooldown parts two tasks, so on both sides of it a group ends.
struct FlowPlace {
    let index: Int
    let count: Int

    init(_ index: Int, of count: Int) { (self.index, self.count) = (index, count) }

    @MainActor init(_ index: Int, in tasks: [RoutineTask], _ data: AppData) {
        let isFirst = index == 0 || data.cooldown(after: tasks[index - 1]) > 0
        let isLast = index == tasks.count - 1 || data.cooldown(after: tasks[index]) > 0
        self.index = isFirst ? 0 : 1
        count = isLast ? (isFirst ? 1 : 2) : 3
    }
}

extension View {
    /// Each task lies on a card of its own, unless the whole routine lies on one.
    func flowTile(_ place: FlowPlace, fill: Color) -> some View { modifier(FlowTile(place: place, fill: fill)) }
}

private struct FlowTile: ViewModifier {
    @Environment(\.corners) private var corners
    let place: FlowPlace
    let fill: Color

    func body(content: Content) -> some View {
        content.background { if !corners.joinsRows { CornerShape(corners.card(place.index, of: place.count)).fill(fill) } }
    }
}

/// What lies between two tasks: a thin line from one badge to the next, and the cooldown beside it.
struct FlowGap: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: RoutineTask
    let look: CooldownMenu.Look

    /// Where the badges of the tasks begin.
    static let start: CGFloat = 14

    var body: some View {
        let shows = look == .button || model.data.cooldown(after: task) > 0
        HStack(spacing: 0) {
            if shows { CooldownMenu(task: task, look: look).transition(.pop(reduceMotion)) }
            Spacer(minLength: 0)
        }
        .padding(.leading, Self.start + 58)
        .frame(minHeight: shows ? (look == .button ? 42 : 32) : corners.joinsRows ? 14 : corners.gap)
        .background(alignment: .leading) {
            if shows || corners.joinsRows { Capsule().fill(Palette.ink.opacity(0.16)).frame(width: 2).padding(.vertical, 3).padding(.leading, Self.start + 21).transition(.opacity) }
        }
    }
}

/// Chooses the cooldown after a task. Where there is none, a plus adds one.
struct CooldownMenu: View {
    /// Quiet between the tasks on the start page, a button where the routine is edited.
    enum Look { case quiet, button }

    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    let task: RoutineTask
    let look: Look

    var body: some View {
        let seconds = model.data.cooldown(after: task)
        Menu {
            Picker("Cooldown after \(task.name)", selection: Binding(get: { seconds }, set: { set($0) })) {
                ForEach(RunSettings.choices(with: seconds), id: \.self) { Text(RunSettings.text($0)).tag($0) }
            }
            .pickerStyle(.inline)
            if seconds > 0 {
                Button("No cooldown", systemImage: "minus.circle", role: .destructive) { set(0) }
            }
        } label: {
            switch look {
            case .quiet: quiet(seconds)
            case .button: button(seconds)
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: seconds)
        .accessibilityLabel("Cooldown after \(task.name)")
        .accessibilityValue(seconds > 0 ? RunSettings.text(seconds) : "None")
        .accessibilityHint(seconds > 0 ? "Changes how long it is" : "Adds one")
        // The start page lies behind the editor, so the two need names of their own.
        .accessibilityIdentifier("\(look == .button ? "edit " : "")cooldown \(task.name)")
    }

    private func set(_ seconds: Int) { withAnimation(.smooth(duration: 0.35)) { model.change { $0.setCooldown(seconds, after: task.id) } } }

    private func quiet(_ seconds: Int) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "cup.and.saucer.fill").font(.footnote)
            Text("\(RunSettings.text(seconds)) cooldown").font(.subheadline).contentTransition(.numericText())
        }
        .foregroundStyle(Palette.soft)
        .frame(minHeight: 32)
        .contentShape(.rect)
    }

    private func button(_ seconds: Int) -> some View {
        let shape = CornerShape(corners.button(height: 32))
        return HStack(spacing: 6) {
            Image(systemName: seconds > 0 ? "cup.and.saucer.fill" : "plus").font(.footnote.weight(.semibold)).contentTransition(.symbolEffect(.replace))
            Text(seconds > 0 ? RunSettings.text(seconds) : "Cooldown").font(.subheadline.weight(.semibold)).contentTransition(.numericText())
            if seconds > 0 { Image(systemName: "chevron.down").font(.caption2.weight(.bold)) }
        }
        .lineLimit(1)
        .foregroundStyle(seconds > 0 ? Tint.orange.ink : Palette.tick)
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .background { shape.fill(seconds > 0 ? Tint.orange.fill : .clear) }
        .overlay { shape.strokeBorder(Palette.ink.opacity(seconds > 0 ? 0 : 0.16), lineWidth: 1.5) }
        .frame(minHeight: 42)
        .contentShape(.rect)
    }
}

/// Every cooldown at once: in one routine, or in all of them.
struct CooldownPicker: View {
    @Environment(AppModel.self) private var model
    /// Nil is every routine.
    var profile: UUID?
    private static let mixed = -1

    private var common: Int? { if let profile { model.data.commonCooldown(in: profile) } else { model.data.commonCooldown } }

    var body: some View {
        let common = common
        Picker("All cooldowns", selection: Binding(get: { common ?? Self.mixed }, set: { set($0) })) {
            if common == nil { Text("Mixed").tag(Self.mixed) }
            Text("Off").tag(0)
            ForEach(RunSettings.choices(with: common ?? 0), id: \.self) { Text(RunSettings.text($0)).tag($0) }
        }
        .accessibilityIdentifier("cooldown")
        // Its width must not grow slowly: until it has grown, iOS writes "…" instead of the new value.
        .transaction { $0.animation = nil }
    }

    private func set(_ seconds: Int) {
        guard seconds != Self.mixed else { return }
        withAnimation(.smooth) { model.change { data in if let profile { data.setCooldowns(seconds, in: profile) } else { data.setCooldown(seconds) } } }
    }
}
