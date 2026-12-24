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
    /// Nil until it is chosen here.
    @State private var cooldown: Int?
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
            Rows {
                if isWater {
                    StepRow(title: "Bottle size", value: "\(bottleML) ml", amount: $bottleML, range: 100...1500, step: 50).tile(0, of: 4).transition(.settle(reduceMotion))
                    StepRow(title: "Daily goal", value: goal == 1 ? "1 bottle" : "\(goal) bottles", amount: $goal, range: 1...12).tile(1, of: 4).transition(.settle(reduceMotion))
                }
                StepRow(title: "Time to finish", value: "\(minutes) min", amount: $minutes, range: 1...180).tile(isWater ? 2 : 0, of: isWater ? 4 : 2)
                cooldownRow.tile(isWater ? 3 : 1, of: isWater ? 4 : 2)
            }
            Text(hint)
                .font(.subheadline)
                .foregroundStyle(Palette.soft)
                .contentTransition(.opacity)
                .padding(.horizontal, 18)
        }
    }

    private var cooldownLength: Int { cooldown ?? original.map { model.data.cooldown(after: $0) } ?? model.data.cooldownForNewTask(in: profile) ?? model.data.running.cooldown }

    private var hint: String {
        if isWater { return "That is \(WaterText.litres(bottleML * goal)) L a day. You can add bottles any time." }
        return "When this time is up or you tap Done, " + (cooldownLength > 0 ? "your cooldown starts. Then comes the next task." : "the next task starts.")
    }

    private var cooldownRow: some View {
        let seconds = cooldownLength
        return HStack {
            Text("Cooldown after it").foregroundStyle(Palette.ink)
            Spacer()
            Picker("Cooldown after it", selection: Binding(get: { seconds }, set: { cooldown = $0 })) {
                Text("Off").tag(0)
                ForEach(RunSettings.choices(with: seconds), id: \.self) { Text(RunSettings.text($0)).tag($0) }
            }
            .accessibilityIdentifier("taskCooldown")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(minHeight: 56)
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
        // What someone chose in the list behind this page in the meantime counts as well.
        let known = original.flatMap { old in model.data.tasks.first { $0.id == old.id } }
        task.cooldown = cooldown ?? (known == nil ? model.data.cooldownForNewTask(in: profile) : known?.cooldown)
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

/// The whole routine of one profile: drag to reorder, swipe to delete, tap to change. Between two tasks a plus adds a cooldown.
struct RoutineEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @State private var editing: RoutineTask?
    @State private var adding = false
    @State private var showsProfiles = false
    /// While tasks are sorted, only they show.
    @State private var mode = EditMode.inactive
    /// Nil shows the one for today.
    @State private var chosen: UUID?

    init(profile: UUID? = nil) { _chosen = State(initialValue: profile) }

    private var profile: UUID { model.data.profile(chosen ?? model.todaysProfile.id).id }

    var body: some View {
        let tasks = model.data.tasks(in: profile)
        NavigationStack {
            List {
                if model.data.usesProfiles { profilePicker }
                ForEach(tasks) { task in row(task, in: tasks) }
                    .onMove { from, to in
                        var order = tasks.map(\.id)
                        order.move(fromOffsets: from, toOffset: to)
                        model.change { $0.setOrder(order, in: profile) }
                    }
                    .onDelete { offsets in
                        let ids = Set(offsets.map { tasks[$0].id })
                        model.change { data in data.tasks.removeAll { ids.contains($0.id) } }
                    }
                Button { adding = true } label: {
                    Label("Add a task", systemImage: "plus").font(.body.weight(.medium)).foregroundStyle(Palette.tick).padding(.horizontal, 20).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.press(0.98))
                .tile()
                .cardRow(above: tasks.isEmpty ? 0 : 12)
                note(tasks.count > 1 ? "Touch and hold a task to move it. Changed tasks count from the next start." : "Changed tasks count from the next start.")
                if tasks.count > 1 {
                    HStack(spacing: 14) {
                        Image(systemName: "cup.and.saucer.fill").foregroundStyle(Tint.orange.ink).frame(width: 24).accessibilityHidden(true)
                        Text("All cooldowns").foregroundStyle(Palette.ink)
                        Spacer(minLength: 8)
                        CooldownPicker(profile: profile).labelsHidden().fixedSize()
                    }
                    .padding(.leading, 18)
                    .padding(.trailing, 8)
                    .frame(minHeight: 56)
                    .tile()
                    .cardRow(above: 22)
                    note("Sets every cooldown in this routine. Tap one between two tasks to change only that one.")
                }
                if !model.data.usesProfiles {
                    Button { showsProfiles = true } label: {
                        HStack {
                            Text("Profiles").foregroundStyle(Palette.ink)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
                        }
                        .padding(.horizontal, 18)
                        .frame(minHeight: 56)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.press(0.98))
                    .tile()
                    .cardRow(above: 22)
                    note("Make a second routine, such as one for work.")
                }
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 1)
            .scrollContentBackground(.hidden)
            .background(Palette.page.ignoresSafeArea())
            .contentMargins(.vertical, 12, for: .scrollContent)
            .animation(.smooth, value: tasks.count)
            .animation(.smooth, value: profile)
            .animation(.smooth, value: mode)
            .navigationTitle("Routine")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showsProfiles) { ProfileList() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { if !tasks.isEmpty { EditButton() } }
                ToolbarItem(placement: .confirmationAction) { DoneButton() }
            }
            .sheet(item: $editing) { TaskEditor(task: $0) }
            .sheet(isPresented: $adding) { TaskEditor(task: nil, profile: profile) }
        }
        .environment(\.editMode, $mode)
    }

    private var profilePicker: some View {
        HStack {
            Text("Profile").foregroundStyle(Palette.ink)
            Spacer()
            Picker("Profile", selection: Binding(get: { profile }, set: { chosen = $0 })) {
                ForEach(model.data.allProfiles) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .accessibilityIdentifier("routineProfile")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(minHeight: 56)
        .tile()
        .cardRow(below: 14)
    }

    private func row(_ task: RoutineTask, in tasks: [RoutineTask]) -> some View {
        let index = tasks.firstIndex { $0.id == task.id } ?? 0, isLast = index == tasks.count - 1, isSorting = mode.isEditing, isJoined = corners.joinsRows
        return VStack(spacing: 0) {
            Button { editing = task } label: {
                HStack(spacing: 14) {
                    Badge(symbol: task.symbol, fill: task.tint.fill, ink: task.tint.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                        Text("\(task.minutes) min\(dayText(task))").font(.subheadline).foregroundStyle(Palette.soft)
                    }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, FlowGap.start)
                .padding(.vertical, 9)
                .contentShape(.rect)
            }
            .buttonStyle(.press(0.98))
            .flowTile(isSorting ? FlowPlace(index, of: tasks.count) : FlowPlace(0, of: 1), fill: Palette.tile)
            if !isLast, !isSorting { FlowGap(task: task, look: .button) }
        }
        .padding(.top, isJoined && index == 0 ? 5 : 0)
        .padding(.bottom, isLast ? (isJoined ? 5 : 0) : isSorting ? CGFloat(corners.gap) : 0)
        .cardRow(fill: isJoined ? CornerShape(corners.card(index, of: tasks.count)) : nil)
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.footnote).foregroundStyle(Palette.soft).padding(.horizontal, 18).cardRow(above: 8)
    }

    private func dayText(_ task: RoutineTask) -> String {
        task.weekdays == RoutineTask.everyDay ? "" : ", " + model.dayNames(task.weekdays)
    }
}

private extension View {
    /// A row of a list that looks like the cards elsewhere. `fill` is its part of a card that goes on in the rows around it.
    func cardRow(above: CGFloat = 0, below: CGFloat = 0, fill: CornerShape? = nil) -> some View {
        listRowInsets(EdgeInsets(top: above, leading: 16, bottom: below, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(ZStack { if let fill { fill.fill(Palette.tile).padding(.horizontal, 16) } })
    }
}
