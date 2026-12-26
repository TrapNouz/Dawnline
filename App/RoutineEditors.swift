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
    /// In seconds.
    @State private var length: Int
    @State private var isWater: Bool
    @State private var bottleML = 500
    @State private var goal = 4
    @State private var weekdays: Set<Int>
    @State private var isHandsFree: Bool
    /// Nil until it is chosen here.
    @State private var cooldown: Int?
    @State private var routine: UUID
    @State private var confirmsDelete = false
    /// Since when its time is being taken right here.
    @State private var since: Date?
    /// One time at a time, and none in the middle of a routine.
    private var canTrack: Bool { since != nil || !model.isRunning && model.data.track == nil }

    /// `routine` is where a new task goes.
    init(task: RoutineTask?, routine: UUID = RoutineProfile.mainID) {
        original = task
        _routine = State(initialValue: task.map { $0.profileID ?? RoutineProfile.mainID } ?? routine)
        _name = State(initialValue: task?.name ?? "")
        _icon = State(initialValue: AutoIcon(symbol: task?.symbol, name: task?.name ?? "", fallback: Self.fallback))
        _length = State(initialValue: task?.length ?? 600)
        _weekdays = State(initialValue: task?.weekdays ?? RoutineTask.everyDay)
        _isHandsFree = State(initialValue: task?.isHandsFree ?? false)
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
                    if model.data.allRoutines.count > 1 { routineRow }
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
                if original == nil { length = 120 }
            } else {
                if trimmed == "Drink water" { name = "" }
                if original == nil { length = 600 }
            }
            followName()
        }
        .onChange(of: name) { followName() }
        // A page pulled down by accident would take the running time with it.
        .interactiveDismissDisabled(since != nil)
    }

    private func followName() { icon.update(name: name, fallback: isWater ? "drop.fill" : Self.fallback) }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rows {
                if isWater {
                    StepRow(title: "Bottle size", value: "\(bottleML) ml", amount: $bottleML, range: 100...1500, step: 50).tile(0, of: 3).transition(.settle(reduceMotion))
                    StepRow(title: "Daily goal", value: goal == 1 ? "1 bottle" : "\(goal) bottles", amount: $goal, range: 1...12).tile(1, of: 3).transition(.settle(reduceMotion))
                }
                LengthRow(length: $length, since: canTrack ? $since : nil).tile(isWater ? 2 : 0, of: isWater ? 3 : sign == nil ? 1 : 2)
                if let sign { HandsFreeRow(sign: sign, isOn: $isHandsFree).tile(1, of: 2).transition(.settle(reduceMotion)) }
            }
            .animation(.smooth(duration: 0.35), value: sign)
            Text(hint)
                .font(.subheadline)
                .foregroundStyle(Palette.soft)
                .contentTransition(.opacity)
                .padding(.horizontal, 18)
            CooldownChips(seconds: Binding(get: { cooldownLength }, set: { cooldown = $0 })).padding(.top, 8)
        }
    }

    /// Nil for a task that can't be heard.
    private var sign: SoundSign? { isWater ? nil : SoundSign.of(icon.symbol) }

    private var cooldownLength: Int { cooldown ?? original.map { model.data.cooldown(after: $0) } ?? model.data.cooldownForNewTask(in: routine) ?? model.data.running.cooldown }

    private var hint: String {
        if isWater { return "That is \(WaterText.litres(bottleML * goal)) L a day. You can add bottles any time." }
        return "When this time is up or you tap Done, " + (cooldownLength > 0 ? "your cooldown starts. Then comes the next task." : "the next task starts.")
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Days").sectionTitle().padding(.horizontal, 4)
            WeekdayPicker(weekdays: $weekdays)
        }
    }

    private var routineRow: some View {
        HStack {
            Text("Routine").foregroundStyle(Palette.ink)
            Spacer()
            Picker("Routine", selection: $routine) {
                ForEach(model.data.allRoutines) { Text(model.data.fullName(of: $0)).tag($0.id) }
            }
            .accessibilityIdentifier("taskProfile")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(minHeight: 56)
        .tile()
    }

    private func save() {
        var task = RoutineTask(id: original?.id ?? UUID(), name: trimmed, symbol: icon.symbol, minutes: 1,
                               kind: isWater ? .water(bottleML: bottleML, goal: goal) : .timed, weekdays: weekdays)
        task.length = length
        task.profileID = routine == RoutineProfile.mainID ? nil : routine
        // What someone chose in the list behind this page in the meantime counts as well.
        let known = original.flatMap { old in model.data.tasks.first { $0.id == old.id } }
        task.cooldown = cooldown ?? (known == nil ? model.data.cooldownForNewTask(in: routine) : known?.cooldown)
        task.isHandsFree = isHandsFree && sign != nil
        model.saveTask(task)
        // It is still being done. The clock goes on in the routine, and asks there at the end.
        if let since { model.startTrack(of: task.id, since: since) }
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
            .linesSwitches()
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
    /// It steps back while a card lies over its page, which has a tick of its own.
    var isQuiet = false
    var body: some View {
        Button { dismiss() } label: { Label("Done", systemImage: "checkmark").foregroundStyle(Palette.onInk) }.tint(Palette.ink.opacity(isQuiet ? 0.3 : 1))
    }
}

/// All of one routine, on every weekday.
struct RoutineEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let routine: UUID
    @State private var open: OpenTask?
    @State private var editing: RoutineTask?
    @State private var adding = false
    /// The order of the tasks is being changed.
    @State private var isMoving = false

    var body: some View {
        let tasks = model.data.tasks(in: routine)
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    TasksTitle(isMoving: $isMoving, canMove: tasks.count > 1, id: "editRoutine", track: tasks.isEmpty || model.isRunning ? nil : { y in
                        withAnimation(TaskDeckLayer.opening) { open = model.tracking(among: tasks, from: y) }
                    })
                    .padding(.horizontal, 16)
                    RoutineFlow(tasks: tasks, routine: routine, isMoving: isMoving, fill: Palette.tile, showsDays: true) { task, y in
                        if model.data.editStyle == .page { editing = task } else {
                            withAnimation(TaskDeckLayer.opening) { open = OpenTask(id: task.id, ids: tasks.map(\.id), y: y) }
                        }
                    }
                    Button { adding = true } label: {
                        Label("Add a task", systemImage: "plus").font(.body.weight(.medium)).foregroundStyle(Palette.tick).padding(.horizontal, 20).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(.rect)
                    }
                    .buttonStyle(.press(0.98))
                    .tile()
                    if tasks.count > 1 {
                        VStack(spacing: 8) {
                            HStack(spacing: 14) {
                                Image(systemName: "cup.and.saucer.fill").foregroundStyle(Tint.orange.ink).frame(width: 24).accessibilityHidden(true)
                                Text("All cooldowns").foregroundStyle(Palette.ink)
                                Spacer(minLength: 8)
                                CooldownPicker(routine: routine).labelsHidden().fixedSize()
                            }
                            .padding(.leading, 18)
                            .padding(.trailing, 8)
                            .frame(minHeight: 56)
                            .tile()
                            Text("Tap Edit to change the order. Changes count from the next start.")
                                .font(.footnote).foregroundStyle(Palette.soft).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18)
                        }
                        .padding(.top, 10)
                        .transition(.settle(reduceMotion))
                    }
                }
                .padding(16)
                .animation(.smooth, value: tasks.count)
            }
            .scrollsForRows()
            .background(Palette.page.ignoresSafeArea())
            .navigationTitle(model.data.fullName(of: model.data.routine(routine)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { DoneButton(isQuiet: open != nil) } }
            .sheet(item: $editing) { TaskEditor(task: $0) }
            .sheet(isPresented: $adding) { TaskEditor(task: nil, routine: routine) }
        }
        .accessibilityHidden(open != nil)
        .ignoresSafeArea(.keyboard)
        .showsCards($open, ground: Palette.page)
    }
}
