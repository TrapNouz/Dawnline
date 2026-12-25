import SwiftUI
import DawnlineCore

/// Everything about a quick task: when it ends, and when it reminds on the way.
struct QuickEditor: View {
    private enum Way: CaseIterable { case length, time }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let task: QuickTask?
    @State private var name: String
    @State private var icon: AutoIcon
    @State private var way: Way
    @State private var minutes: Int
    @State private var time: Date
    @State private var reminders: [Int]
    /// Nothing about its time was touched, so it goes on as it is.
    @State private var isSameTime = true
    private static let usual = [1, 5, 10, 15, 20, 30, 45, 60]

    init(task: QuickTask? = nil, name: String = "") {
        self.task = task
        let name = task?.name ?? name, now = Date.now, left = Int(((task?.remaining(at: now) ?? 600) / 60).rounded(.up))
        _name = State(initialValue: name)
        _icon = State(initialValue: AutoIcon(symbol: task?.symbol ?? IconCatalog.match(name), name: name, fallback: QuickTask.symbol))
        _way = State(initialValue: task == nil ? .length : .time)
        _minutes = State(initialValue: max(1, left))
        _time = State(initialValue: task?.end ?? now.addingTimeInterval(1800))
        _reminders = State(initialValue: task?.reminders ?? [])
    }

    /// For an open page the clock goes on, so everything on it follows the time.
    private func end(at now: Date) -> Date {
        if let task, isSameTime { return task.end }
        return way == .length ? now.addingTimeInterval(Double(minutes) * 60) : QuickTask.next(time, after: now, calendar: model.calendar)
    }
    private func start(at now: Date) -> Date { if let task, isSameTime { task.start } else { now } }
    private func length(at now: Date) -> Int { max(1, Int((end(at: now).timeIntervalSince(start(at: now)) / 60).rounded())) }

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { time in page(at: max(time.date, .now)) }
                .editorPage(title: task == nil ? "New quick task" : "Edit quick task", top: Palette.skyTop, canSave: true, save: save)
        }
        .onChange(of: name) { icon.update(name: name, fallback: QuickTask.symbol) }
    }

    private func page(at now: Date) -> some View {
        let length = length(at: now)
        return ScrollView {
            VStack(spacing: 18) {
                EditorHeader(symbol: icon.symbol, tint: .orange, prompt: "What is it?", name: $name)
                Picker("Ends", selection: Binding(get: { way }, set: { change($0) })) {
                    Text("Ends in").tag(Way.length)
                    Text("Ends at").tag(Way.time)
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                Group { if way == .length { lengths } else { endTime } }.transition(.swap(reduceMotion))
                VStack(alignment: .leading, spacing: 10) {
                    Text("Reminders").sectionTitle().padding(.horizontal, 4)
                    rows(at: now, length: length)
                }
                Text(goodbye(at: end(at: now), now: now))
                    .font(.subheadline)
                    .foregroundStyle(Palette.soft)
                    .multilineTextAlignment(.center)
                    .contentTransition(.numericText())
                IconPicker(name: name, icon: $icon)
            }
            .padding(16)
            .animation(.smooth(duration: 0.3), value: way)
            .animation(.smooth(duration: 0.3), value: reminders)
            .animation(.smooth(duration: 0.3), value: minutes)
        }
    }

    private func goodbye(at end: Date, now: Date) -> String {
        let time = end.formatted(date: .omitted, time: .shortened)
        return model.calendar.isDate(end, inSameDayAs: now) ? "It disappears by itself at \(time)." : "It disappears by itself tomorrow at \(time)."
    }

    private func change(_ new: Way) {
        // The other way starts with what was chosen before.
        if new == .time { time = end(at: .now) } else { minutes = min(QuickTask.longest, max(1, Int((end(at: .now).timeIntervalSinceNow / 60).rounded()))) }
        way = new
    }

    // MARK: When it ends

    private var lengths: some View {
        let columns = typeSize.isAccessibilitySize ? 2 : 4
        return VStack(spacing: 6) {
            ForEach(Array(stride(from: 0, to: Self.usual.count, by: columns)), id: \.self) { start in
                HStack(spacing: 6) {
                    ForEach(Self.usual[start..<min(start + columns, Self.usual.count)], id: \.self) { length in
                        Button { set(length) } label: { LengthFace(text: QuickTask.text(length), on: length == minutes) }
                            .buttonStyle(.press(0.94))
                            .accessibilityAddTraits(length == minutes ? .isSelected : [])
                            .accessibilityIdentifier("length \(length)")
                    }
                }
            }
            StepRow(title: "Exactly", value: QuickTask.text(minutes), amount: Binding(get: { minutes }, set: { set($0) }), range: QuickTask.shortest...QuickTask.longest, step: minutes < 60 ? 1 : 15)
                // It has room of its own around it.
                .padding([.horizontal, .bottom], -8)
        }
        .padding(14)
        .tile()
        .sensoryFeedback(.selection, trigger: minutes)
    }

    private func set(_ length: Int) {
        isSameTime = false
        minutes = length
    }

    private var endTime: some View {
        DatePicker("Ends at", selection: Binding(get: { time }, set: { (time, isSameTime) = ($0, false) }), displayedComponents: .hourAndMinute)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .frame(minHeight: 56)
            .tile()
            .accessibilityIdentifier("quickEnd")
    }

    // MARK: Reminders on the way

    private func rows(at now: Date, length: Int) -> some View {
        let kept = reminders.filter { $0 < length }, start = start(at: now), next = QuickTask.nextReminder(for: length, besides: kept), count = kept.count + (next == nil ? 1 : 2)
        return Rows {
            ForEach(Array(kept.enumerated()), id: \.element) { index, minute in
                HStack(spacing: 6) {
                    Menu {
                        Picker("Remind after", selection: Binding(get: { minute }, set: { move(minute, to: $0) })) {
                            ForEach(QuickTask.reminderChoices(for: length).filter { $0 == minute || !kept.contains($0) }, id: \.self) { Text("After \(QuickTask.text($0))").tag($0) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        line("After \(QuickTask.text(minute))", at: start.addingTimeInterval(Double(minute) * 60), opens: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("reminder \(minute)")
                    Button { reminders.removeAll { $0 == minute } } label: {
                        Image(systemName: "minus.circle.fill").font(.title3).foregroundStyle(Palette.quietInk).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.press(0.85))
                    .accessibilityLabel("Remove the reminder after \(QuickTask.text(minute))")
                }
                .padding(.leading, 18)
                .padding(.trailing, 6)
                .padding(.vertical, 6)
                .tile(index, of: count)
                .transition(.settle(reduceMotion))
            }
            line("At the end", at: end(at: now), opens: false).padding(.horizontal, 18).padding(.vertical, 6).tile(kept.count, of: count)
            if let next {
                Button { reminders = (kept + [next]).sorted() } label: {
                    Label("Add a reminder", systemImage: "plus").font(.body.weight(.medium)).foregroundStyle(Palette.tick)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.press(0.98))
                .tile(count - 1, of: count)
                .accessibilityIdentifier("addReminder")
            }
        }
    }

    private func move(_ minute: Int, to new: Int) { reminders = (reminders.filter { $0 != minute } + [new]).sorted() }

    private func line(_ title: LocalizedStringKey, at date: Date, opens: Bool) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(Palette.ink)
            if opens { Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true) }
            Spacer(minLength: 8)
            Text(date.formatted(date: .omitted, time: .shortened)).foregroundStyle(Palette.soft).monospacedDigit()
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    private func save() {
        let now = Date.now
        let new = QuickTask(id: task?.id ?? UUID(), name: name, symbol: icon.symbol, end: end(at: now), reminders: reminders, now: start(at: now))
        withAnimation(Motion.behindSheet) { model.saveQuick(new) }
        dismiss()
    }
}
