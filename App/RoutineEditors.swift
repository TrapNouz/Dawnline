import SwiftUI
import DawnlineCore

/// Adds or changes one routine task.
struct TaskEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private let original: RoutineTask?
    @State private var name: String
    @State private var icon: AutoIcon
    @State private var minutes: Int
    @State private var isWater: Bool
    @State private var bottleML = 500
    @State private var goal = 4
    @State private var weekdays: Set<Int>
    @State private var confirmsDelete = false

    init(task: RoutineTask?) {
        original = task
        _name = State(initialValue: task?.name ?? "")
        _icon = State(initialValue: AutoIcon(symbol: task?.symbol, name: task?.name ?? "", fallback: Self.fallback))
        _minutes = State(initialValue: task?.minutes ?? 10)
        _weekdays = State(initialValue: task?.weekdays ?? RoutineTask.everyDay)
        if case .water(let ml, let count)? = task?.kind {
            _isWater = State(initialValue: true)
            _bottleML = State(initialValue: ml)
            _goal = State(initialValue: count)
        } else {
            _isWater = State(initialValue: false)
        }
    }

    private static let fallback = "sun.max.fill"
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmed.isEmpty && !weekdays.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    EditorHeader(symbol: icon.symbol, tint: isWater ? .blue : .orange, prompt: "Task name", name: $name)
                    Picker("Kind", selection: $isWater) {
                        Text("Timed task").tag(false)
                        Text("Water").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.large)
                    IconPicker(name: name, icon: $icon)
                    steps
                    days
                    if original != nil {
                        Button("Delete task", role: .destructive) { confirmsDelete = true }
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .tint(.red)
                            .tile()
                            .confirmationDialog("Delete this task?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) {
                                    if let original { model.deleteTask(original.id) }
                                    dismiss()
                                }
                            }
                    }
                }
                .padding(16)
            }
            .editorPage(title: original == nil ? "New task" : "Edit task", top: Palette.dawnTop, canSave: canSave, save: save)
        }
        .onChange(of: isWater) { _, water in
            if water {
                if trimmed.isEmpty { name = "Drink water" }
                if original == nil { minutes = 2 }
            } else {
                if trimmed == "Drink water" { name = "" }
                if original == nil { minutes = 10 }
            }
            followName()
        }
        .onChange(of: name) { followName() }
    }

    private func followName() { icon.update(name: name, fallback: isWater ? "drop.fill" : Self.fallback) }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 3) {
                if isWater {
                    StepRow(title: "Bottle size", value: "\(bottleML) ml", amount: $bottleML, range: 100...1500, step: 50).tile(0, of: 3)
                    StepRow(title: "Daily goal", value: goal == 1 ? "1 bottle" : "\(goal) bottles", amount: $goal, range: 1...12).tile(1, of: 3)
                }
                StepRow(title: "Time to finish", value: "\(minutes) min", amount: $minutes, range: 1...180).tile(isWater ? 2 : 0, of: isWater ? 3 : 1)
            }
            Text(isWater ? "That is \(WaterText.litres(bottleML * goal)) L a day. You can add bottles any time."
                         : "The next task starts when this time is up. Finish early and the rest is free time.")
                .font(.subheadline)
                .foregroundStyle(Palette.soft)
                .padding(.horizontal, 18)
        }
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Days").sectionTitle().padding(.horizontal, 4)
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { offset in
                    let day = (model.calendar.firstWeekday - 1 + offset) % 7 + 1
                    let on = weekdays.contains(day)
                    Button { if on { weekdays.remove(day) } else { weekdays.insert(day) } } label: {
                        Text(model.calendar.veryShortWeekdaySymbols[day - 1])
                            .font(.body.weight(.semibold))
                            .foregroundStyle(on ? Palette.toneInk : Palette.quietInk)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background { ScallopShape(amount: on ? 1 : 0).fill(on ? Palette.tone : .clear) }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(model.calendar.weekdaySymbols[day - 1])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(10)
            .tile()
            .animation(.spring(duration: 0.35, bounce: 0.3), value: weekdays)
            .sensoryFeedback(.selection, trigger: weekdays)
        }
    }

    private func save() {
        model.saveTask(RoutineTask(id: original?.id ?? UUID(), name: trimmed, symbol: icon.symbol, minutes: minutes,
                                   kind: isWater ? .water(bottleML: bottleML, goal: goal) : .timed, weekdays: weekdays))
        dismiss()
    }
}

extension View {
    /// The shared frame of an editor: soft colour at the top, Cancel and Save in the bar.
    func editorPage(title: LocalizedStringKey, top: Color, canSave: Bool, save: @escaping () -> Void) -> some View {
        modifier(EditorPage(title: title, top: top, canSave: canSave, save: save))
    }
}

private struct EditorPage: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let top: Color
    let canSave: Bool
    let save: () -> Void

    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.interactively)
            .background {
                Palette.page
                    .overlay(alignment: .top) { LinearGradient(colors: [top, Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 360) }
                    .ignoresSafeArea()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() }.tint(Palette.ink) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) { Label("Save", systemImage: "checkmark").foregroundStyle(canSave ? Palette.onInk : Palette.quietInk) }
                        .tint(Palette.ink)
                        .disabled(!canSave)
                        .accessibilityIdentifier("save")
                }
            }
    }
}

/// The round tick that closes a sheet.
struct DoneButton: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button { dismiss() } label: { Label("Done", systemImage: "checkmark").foregroundStyle(Palette.onInk) }.tint(Palette.ink)
    }
}

/// The whole routine: drag to reorder, swipe to delete, tap to change.
struct RoutineEditor: View {
    @Environment(AppModel.self) private var model
    @State private var editing: RoutineTask?
    @State private var adding = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.data.tasks) { task in
                        Button { editing = task } label: {
                            HStack(spacing: 14) {
                                Badge(symbol: task.symbol, fill: task.tint.fill, ink: task.tint.ink)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(task.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                                    Text("\(task.minutes) min\(dayText(task))").font(.subheadline).foregroundStyle(Palette.soft)
                                }
                            }
                        }
                    }
                    .onMove { from, to in model.change { $0.tasks.move(fromOffsets: from, toOffset: to) } }
                    .onDelete { offsets in model.change { $0.tasks.remove(atOffsets: offsets) } }
                    Button("Add a task", systemImage: "plus") { adding = true }
                } footer: {
                    Text("Touch and hold a task to move it. Changes apply the next time you start.")
                }
            }
            .navigationTitle("Routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { DoneButton() }
            }
            .sheet(item: $editing) { TaskEditor(task: $0) }
            .sheet(isPresented: $adding) { TaskEditor(task: nil) }
        }
    }

    private func dayText(_ task: RoutineTask) -> String {
        if task.weekdays == RoutineTask.everyDay { return "" }
        let first = model.calendar.firstWeekday
        let days = task.weekdays.sorted { ($0 - first + 7) % 7 < ($1 - first + 7) % 7 }
        return ", " + days.map { model.calendar.shortWeekdaySymbols[$0 - 1] }.joined(separator: " ")
    }
}
