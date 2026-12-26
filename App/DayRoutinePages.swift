import SwiftUI
import DawnlineCore

/// Adds or changes one of the routines of a day.
struct DayRoutineEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    /// What a new routine begins with.
    private enum Beginning: Hashable { case nothing, preset(RoutinePreset), copy(UUID) }

    private let original: DayRoutine?
    /// The profile a new one goes to.
    private let profile: UUID
    @State private var name: String
    @State private var icon: AutoIcon
    @State private var hasTime: Bool
    @State private var minutes: Int
    @State private var beginning = Beginning.nothing
    @State private var showsTasks = false
    @State private var confirmsDelete = false

    init(routine: DayRoutine?, profile: UUID) {
        original = routine
        self.profile = routine?.profile ?? profile
        _name = State(initialValue: routine?.name ?? "")
        _icon = State(initialValue: AutoIcon(symbol: routine?.symbol, name: routine?.name ?? "", fallback: DayRoutine.symbol))
        _hasTime = State(initialValue: routine?.minutes != nil)
        _minutes = State(initialValue: routine?.minutes ?? 21 * 60)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    EditorHeader(symbol: icon.symbol, tint: .orange, prompt: "Routine name", name: $name)
                    IconPicker(name: name, icon: $icon)
                    if let original { taskRow(original) } else { startWith }
                    startTime
                    if let original, model.data.hasSeveralRoutines(in: original.profile) { deleteButton(original) }
                }
                .padding(16)
            }
            .editorPage(title: original == nil ? "New routine" : "Edit routine", top: Palette.dawnTop, canSave: !trimmed.isEmpty, save: save)
        }
        .onChange(of: name) { icon.update(name: name, fallback: DayRoutine.symbol) }
        .sheet(isPresented: $showsTasks) { RoutineEditor(routine: original?.id ?? RoutineProfile.mainID) }
    }

    private func taskRow(_ routine: DayRoutine) -> some View {
        Button { showsTasks = true } label: {
            HStack {
                Text("Tasks").foregroundStyle(Palette.ink)
                Spacer()
                Text(model.summary(of: routine.id)).foregroundStyle(Palette.soft)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.98))
        .tile()
        .accessibilityIdentifier("routineTasks")
    }

    private var startWith: some View {
        HStack {
            Text("Start with").foregroundStyle(Palette.ink)
            Spacer()
            Picker("Start with", selection: $beginning) {
                Text("No tasks").tag(Beginning.nothing)
                Section("Ready-made") { ForEach(RoutinePreset.all) { Text($0.name).tag(Beginning.preset($0)) } }
                let mine = model.data.allRoutines.filter { !model.data.tasks(in: $0.id).isEmpty }
                if !mine.isEmpty { Section("A copy of") { ForEach(mine) { Text(model.data.fullName(of: $0)).tag(Beginning.copy($0.id)) } } }
            }
            .accessibilityIdentifier("startWith")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(minHeight: 56)
        .tile()
    }

    private var startTime: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rows {
                Toggle("Start time", isOn: $hasTime.animation(.smooth))
                    .padding(.horizontal, 18)
                    .frame(minHeight: 56)
                    .tile(0, of: hasTime ? 2 : 1)
                    .zIndex(1)
                    .accessibilityIdentifier("routineTime")
                if hasTime {
                    DatePicker("Time", selection: $minutes.time(in: model.calendar), displayedComponents: .hourAndMinute)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 56)
                        .tile(1, of: 2)
                        .transition(.unfold(0, reduceMotion: reduceMotion))
                }
            }
            Text(hasTime ? "A notification tells you when it starts, and the Routine page shows it by itself from an hour before." : "Without a start time, you start it whenever you like.")
                .font(.subheadline).foregroundStyle(Palette.soft).contentTransition(.opacity).padding(.horizontal, 18)
        }
        .foregroundStyle(Palette.ink)
    }

    private func deleteButton(_ routine: DayRoutine) -> some View {
        Button("Delete routine", role: .destructive) { confirmsDelete = true }
            .frame(maxWidth: .infinity, minHeight: 54)
            .tint(.red)
            .tile()
            .confirmationDialog("Delete \(routine.name) and its tasks?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    withAnimation(Motion.behindSheet) { model.removeRoutine(routine.id) }
                    dismiss()
                }
            }
    }

    private func save() {
        // Someone may have started it, or changed it in Obsidian, while this page was open.
        var routine = original.map { model.data.routine($0.id) } ?? DayRoutine(name: trimmed, profile: profile)
        (routine.name, routine.symbol, routine.minutes) = (trimmed, icon.symbol, hasTime ? minutes : nil)
        withAnimation(Motion.behindSheet) {
            model.change { data in
                data.save(routine)
                switch beginning {
                case .nothing: break
                case .preset(let preset): data.add(preset, replacing: false, to: routine.id)
                case .copy(let id): data.copyTasks(from: id, to: routine.id)
                }
            }
        }
        // The light goes there once the page is back in its button.
        if original == nil { model.show(routine.id, after: 0.5) }
        if hasTime { Task { await model.askForNotifications() } }
        dismiss()
    }
}

/// The routines of today's profile. Reached from Settings.
struct DayRoutineList: View {
    @Environment(AppModel.self) private var model
    @State private var editing: DayRoutine?
    @State private var isAdding = false

    var body: some View {
        let profile = model.todaysProfile
        PlainList {
            Section {
                ForEach(model.data.routines(in: profile.id)) { routine in
                    Button { editing = routine } label: { row(routine) }.accessibilityIdentifier("edit \(routine.name)")
                }
                Button("Add a routine", systemImage: "plus") { isAdding = true }.accessibilityIdentifier("addRoutineHere")
            } footer: {
                Text(model.data.usesProfiles ? "These are the routines of \(profile.name). Each profile has its own." : "For the morning, the gym, the evening or anything else. Each routine has its own tasks and start time.")
            }
        }
        .animation(.smooth, value: model.data.moreRoutines)
        .navigationTitle("Routines")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { DayRoutineEditor(routine: $0, profile: $0.profile) }
        .sheet(isPresented: $isAdding) { DayRoutineEditor(routine: nil, profile: profile.id) }
    }

    private func row(_ routine: DayRoutine) -> some View {
        HStack(spacing: 14) {
            Badge(symbol: routine.symbol, fill: Tint.orange.fill, ink: Tint.orange.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(model.summary(of: routine.id)).font(.subheadline).foregroundStyle(Palette.soft)
            }
            Spacer(minLength: 0)
            if let minutes = routine.minutes { Text(model.timeText(minutes)).foregroundStyle(Palette.soft) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The way to a second routine, under the tasks of the only one.
struct AddRoutineRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.sheet = .newRoutine } label: {
            HStack(spacing: 14) {
                Badge(symbol: "plus", fill: Tint.orange.fill, ink: Tint.orange.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add another routine").font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    Text("For the evening, the gym or anything else").font(.subheadline).foregroundStyle(Palette.soft)
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .onCard()
        }
        .buttonStyle(.press)
        .opensPage("newRoutine")
        .accessibilityIdentifier("addRoutine")
    }
}
