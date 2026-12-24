import SwiftUI
import DawnlineCore

/// Adds or changes one routine task.
struct TaskEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    private let original: RoutineTask?
    @State private var name: String
    @State private var icon: AutoIcon
    @State private var minutes: Int
    @State private var isWater: Bool
    @State private var bottleML = 500
    @State private var goal = 4
    @State private var weekdays: Set<Int>
    @State private var profile: UUID
    @State private var confirmsDelete = false

    /// `profile` is where a new task goes.
    init(task: RoutineTask?, profile: UUID = RoutineProfile.mainID) {
        original = task
        _profile = State(initialValue: task.map { $0.profileID ?? RoutineProfile.mainID } ?? profile)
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
                    if model.data.usesProfiles { profileRow }
                    if original != nil {
                        Button("Delete task", role: .destructive) { confirmsDelete = true }
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .tint(.red)
                            .tile()
                            .confirmationDialog("Delete this task?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) {
                                    if let original { model.deleteTaskAfterClosing(original.id) }
                                    dismiss()
                                }
                            }
                    }
                }
                .padding(16)
                .animation(.smooth(duration: 0.35), value: isWater)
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
                    StepRow(title: "Bottle size", value: "\(bottleML) ml", amount: $bottleML, range: 100...1500, step: 50).tile(0, of: 3).transition(.settle(reduceMotion))
                    StepRow(title: "Daily goal", value: goal == 1 ? "1 bottle" : "\(goal) bottles", amount: $goal, range: 1...12).tile(1, of: 3).transition(.settle(reduceMotion))
                }
                StepRow(title: "Time to finish", value: "\(minutes) min", amount: $minutes, range: 1...180).tile(isWater ? 2 : 0, of: isWater ? 3 : 1)
            }
            Text(isWater ? "That is \(WaterText.litres(bottleML * goal)) L a day. You can add bottles any time."
                         : "When this time is up or you tap Done, your cooldown starts. Then comes the next task.")
                .font(.subheadline)
                .foregroundStyle(Palette.soft)
                .contentTransition(.opacity)
                .padding(.horizontal, 18)
        }
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Days").sectionTitle().padding(.horizontal, 4)
            WeekdayPicker(weekdays: $weekdays)
        }
    }

    private var profileRow: some View {
        HStack {
            Text("Profile").foregroundStyle(Palette.ink)
            Spacer()
            Picker("Profile", selection: $profile) {
                ForEach(model.data.allProfiles) { Text($0.name).tag($0.id) }
            }
            .accessibilityIdentifier("taskProfile")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(minHeight: 56)
        .tile()
    }

    private func save() {
        var task = RoutineTask(id: original?.id ?? UUID(), name: trimmed, symbol: icon.symbol, minutes: minutes,
                               kind: isWater ? .water(bottleML: bottleML, goal: goal) : .timed, weekdays: weekdays)
        task.profileID = profile == RoutineProfile.mainID ? nil : profile
        model.saveTask(task)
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

/// How long the break between two tasks is. The same everywhere.
struct CooldownPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Picker("Cooldown", selection: Binding(get: { model.data.running.cooldown }, set: { new in withAnimation(.smooth) { model.change { $0.setCooldown(new) } } })) {
            ForEach(RunSettings.cooldowns, id: \.self) { Text($0 == 0 ? "Off" : RunSettings.text($0)).tag($0) }
        }
        .accessibilityIdentifier("cooldown")
    }
}

/// The whole routine of one profile: drag to reorder, swipe to delete, tap to change.
struct RoutineEditor: View {
    @Environment(AppModel.self) private var model
    @State private var editing: RoutineTask?
    @State private var adding = false
    /// Nil shows the one for today.
    @State private var chosen: UUID?

    init(profile: UUID? = nil) { _chosen = State(initialValue: profile) }

    private var profile: UUID { model.data.profile(chosen ?? model.todaysProfile.id).id }

    var body: some View {
        let tasks = model.data.tasks(in: profile)
        NavigationStack {
            List {
                if model.data.usesProfiles {
                    Section {
                        Picker("Profile", selection: Binding(get: { profile }, set: { chosen = $0 })) {
                            ForEach(model.data.allProfiles) { Text($0.name).tag($0.id) }
                        }
                        .accessibilityIdentifier("routineProfile")
                    }
                }
                Section {
                    ForEach(tasks) { task in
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
                    .onMove { from, to in
                        var order = tasks.map(\.id)
                        order.move(fromOffsets: from, toOffset: to)
                        model.change { $0.setOrder(order, in: profile) }
                    }
                    .onDelete { offsets in
                        let ids = Set(offsets.map { tasks[$0].id })
                        model.change { data in data.tasks.removeAll { ids.contains($0.id) } }
                    }
                    Button("Add a task", systemImage: "plus") { adding = true }
                } footer: {
                    Text("Touch and hold a task to move it. Changes apply the next time you start.")
                }
                Section {
                    CooldownPicker()
                } footer: {
                    Text("The break between two tasks. You can cut it short or add a minute while it runs.")
                }
                if !model.data.usesProfiles {
                    Section {
                        NavigationLink("Profiles", destination: ProfileList())
                    } footer: {
                        Text("Make a second routine, such as one for work.")
                    }
                }
            }
            .animation(.smooth, value: tasks.count)
            .animation(.smooth, value: profile)
            .navigationTitle("Routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { DoneButton() }
            }
            .sheet(item: $editing) { TaskEditor(task: $0) }
            .sheet(isPresented: $adding) { TaskEditor(task: nil, profile: profile) }
        }
    }

    private func dayText(_ task: RoutineTask) -> String {
        task.weekdays == RoutineTask.everyDay ? "" : ", " + model.dayNames(task.weekdays)
    }
}
