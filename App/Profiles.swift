import SwiftUI
import DawnlineCore

/// Switches between routines from the start screen. Only there once a second profile exists.
struct ProfileMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let current = model.todaysProfile
        Menu {
            Picker("Profile", selection: Binding(get: { current.id }, set: { id in withAnimation(.smooth) { model.useProfile(id) } })) {
                ForEach(model.data.allProfiles) { Label($0.name, systemImage: $0.symbol).tag($0.id) }
            }
            Button("Edit profiles", systemImage: "slider.horizontal.3") { model.sheet = .profiles }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: current.symbol).font(.system(size: 16, weight: .semibold)).contentTransition(.symbolEffect(.replace))
                Text(current.name).font(.body.weight(.semibold)).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption.weight(.bold)).opacity(0.6)
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 46)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onGlass(in: .capsule)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("Profile")
        .accessibilityValue(current.name)
        .accessibilityIdentifier("profileMenu")
    }
}

/// Every profile, and the dates that have one of their own.
struct ProfileList: View {
    @Environment(AppModel.self) private var model
    @State private var editing: RoutineProfile?
    @State private var isAdding = false
    @State private var isPlanning = false

    var body: some View {
        let planned = model.data.plannedDays(calendar: model.calendar)
        PlainList {
            Section {
                ForEach(model.data.allProfiles) { profile in
                    Button { editing = profile } label: { row(profile) }
                }
                Button("Add a profile", systemImage: "plus") { isAdding = true }.accessibilityIdentifier("addProfile")
            } footer: {
                Text("For work days, weekends, holidays or anything else. Each profile has its own routines.")
            }
            if model.data.usesProfiles {
                Section {
                    ForEach(planned) { day in
                        HStack(spacing: 14) {
                            Badge(symbol: day.profile.symbol, fill: Tint.blue.fill, ink: Tint.blue.ink)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(day.day.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                                Text(day.profile.name).font(.subheadline).foregroundStyle(Palette.soft)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .onDelete { offsets in
                        let days = offsets.map { planned[$0].day }
                        model.change { data in for day in days { data.plan(nil, on: day, calendar: model.calendar) } }
                    }
                    Button("Choose a date", systemImage: "calendar") { isPlanning = true }.accessibilityIdentifier("planDay")
                } header: {
                    Text("Dates")
                } footer: {
                    Text("On a date you choose, that profile is on by itself, whatever is used on other days. Swipe to remove one.")
                }
            }
        }
        .animation(.smooth, value: model.data.allProfiles)
        .animation(.smooth, value: planned.map(\.day))
        .navigationTitle("Profiles")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { ProfileEditor(profile: $0) }
        .sheet(isPresented: $isAdding) { ProfileEditor(profile: nil) }
        .sheet(isPresented: $isPlanning) { DayPlanner() }
    }

    private func row(_ profile: RoutineProfile) -> some View {
        HStack(spacing: 14) {
            Badge(symbol: profile.symbol, fill: Tint.orange.fill, ink: Tint.orange.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(detail(profile)).font(.subheadline).foregroundStyle(Palette.soft)
            }
            Spacer(minLength: 0)
            if model.data.usesProfiles, profile.id == model.todaysProfile.id {
                Text("Today").font(.subheadline.weight(.medium)).foregroundStyle(Palette.tick)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func detail(_ profile: RoutineProfile) -> String {
        let routines = model.data.routines(in: profile.id)
        var parts = [routines.count > 1 ? "\(routines.count) routines" : model.summary(of: profile.id)]
        if !profile.weekdays.isEmpty { parts.append(model.dayNames(profile.weekdays)) }
        return parts.joined(separator: ", ")
    }
}

/// Adds or changes a profile.
struct ProfileEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    private let original: RoutineProfile?
    @State private var name: String
    @State private var icon: AutoIcon
    @State private var weekdays: Set<Int>
    @State private var hasOwnTime: Bool
    @State private var minutes: Int
    /// Whose tasks a new profile starts with. Nil starts empty.
    @State private var copied: UUID?
    @State private var showsTasks = false
    @State private var confirmsDelete = false

    init(profile: RoutineProfile?) {
        original = profile
        _name = State(initialValue: profile?.name ?? "")
        _icon = State(initialValue: AutoIcon(symbol: profile?.symbol, name: profile?.name ?? "", fallback: Self.fallback))
        _weekdays = State(initialValue: profile?.weekdays ?? [])
        _hasOwnTime = State(initialValue: profile?.minutes != nil)
        _minutes = State(initialValue: profile?.minutes ?? 7 * 60)
    }

    private static let fallback = "person.fill"
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    EditorHeader(symbol: icon.symbol, tint: .orange, prompt: "Profile name", name: $name)
                    IconPicker(name: name, icon: $icon)
                    if let original {
                        // Several routines have their own pages, on the line of the day and in Settings.
                        if !model.data.hasSeveralRoutines(in: original.id) { taskRow(original.id) }
                    } else { startWith }
                    days
                    startTime
                    if let original, original.id != RoutineProfile.mainID { deleteButton(original) }
                }
                .padding(16)
            }
            .editorPage(title: original == nil ? "New profile" : "Edit profile", top: Palette.dawnTop, canSave: !trimmed.isEmpty, save: save)
        }
        .onChange(of: name) { icon.update(name: name, fallback: Self.fallback) }
        .onAppear { if original?.minutes == nil { minutes = model.data.morning.minutes } }
        .sheet(isPresented: $showsTasks) { RoutineEditor(routine: original?.id ?? RoutineProfile.mainID) }
    }

    private func taskRow(_ id: UUID) -> some View {
        Button { showsTasks = true } label: {
            HStack {
                Text("Tasks").foregroundStyle(Palette.ink)
                Spacer()
                Text(model.summary(of: id)).foregroundStyle(Palette.soft)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.98))
        .tile()
        .accessibilityIdentifier("profileTasks")
    }

    private var startWith: some View {
        HStack {
            Text("Start with").foregroundStyle(Palette.ink)
            Spacer()
            Picker("Start with", selection: $copied) {
                Text("No tasks").tag(UUID?.none)
                ForEach(model.data.allProfiles.filter { !model.data.tasks(in: $0.id).isEmpty }) { Text("A copy of \($0.name)").tag(UUID?.some($0.id)) }
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(minHeight: 56)
        .tile()
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Use it by itself on").sectionTitle().padding(.horizontal, 4)
            WeekdayPicker(weekdays: $weekdays)
            Text(weekdays.isEmpty ? "No days: you choose this profile yourself, or for a date." : "Other profiles are not used on these days, unless you choose one.")
                .font(.subheadline)
                .foregroundStyle(Palette.soft)
                .contentTransition(.opacity)
                .animation(.smooth(duration: 0.3), value: weekdays.isEmpty)
                .padding(.horizontal, 18)
        }
    }

    private var startTime: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rows {
                Toggle("Its own start time", isOn: $hasOwnTime.animation(.smooth))
                    .padding(.horizontal, 18)
                    .frame(minHeight: 56)
                    .tile(0, of: hasOwnTime ? 2 : 1)
                    .zIndex(1)
                if hasOwnTime {
                    DatePicker("Start time", selection: $minutes.time(in: model.calendar), displayedComponents: .hourAndMinute)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 56)
                        .tile(1, of: 2)
                        .transition(.unfold(0, reduceMotion: reduceMotion))
                }
            }
            if hasOwnTime, !model.data.morning.reminds {
                Text("Works once it is on in Settings › Start time.").font(.subheadline).foregroundStyle(Palette.soft).padding(.horizontal, 18).transition(.settle(reduceMotion))
            }
        }
        .foregroundStyle(Palette.ink)
    }

    private func deleteButton(_ profile: RoutineProfile) -> some View {
        Button("Delete profile", role: .destructive) { confirmsDelete = true }
            .frame(maxWidth: .infinity, minHeight: 54)
            .tint(.red)
            .tile()
            .confirmationDialog("Delete \(profile.name) and its tasks?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    withAnimation(Motion.behindSheet) { model.change { $0.removeProfile(profile.id) } }
                    dismiss()
                }
            }
    }

    private func save() {
        // The name of its routine stays.
        var profile = original.map { model.data.profile($0.id) } ?? RoutineProfile(name: trimmed)
        (profile.name, profile.symbol, profile.weekdays, profile.minutes) = (trimmed, icon.symbol, weekdays, hasOwnTime ? minutes : nil)
        withAnimation(Motion.behindSheet) {
            model.change { data in
                data.save(profile)
                if let copied {
                    data.copyTasks(from: copied, to: profile.id)
                    data.copyMoreRoutines(from: copied, to: profile.id)
                }
            }
        }
        dismiss()
    }
}

/// Gives one date a profile.
struct DayPlanner: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var day = Date.now
    @State private var profile: UUID?

    var body: some View {
        NavigationStack {
            PlainForm {
                Section {
                    DatePicker("Date", selection: $day, in: model.calendar.startOfDay(for: .now)..., displayedComponents: .date).datePickerStyle(.graphical)
                }
                Section {
                    Picker("Profile", selection: Binding(get: { profile ?? model.data.profiles.first?.id ?? RoutineProfile.mainID }, set: { profile = $0 })) {
                        ForEach(model.data.allProfiles) { Text($0.name).tag($0.id) }
                    }
                    .accessibilityIdentifier("dayProfile")
                }
            }
            .navigationTitle("Choose a date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() }.tint(Palette.ink) }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        let id = profile ?? model.data.profiles.first?.id ?? RoutineProfile.mainID
                        withAnimation(Motion.behindSheet) { model.change { $0.plan(id, on: day, calendar: model.calendar) } }
                        dismiss()
                    } label: { Label("Save", systemImage: "checkmark").foregroundStyle(Palette.onInk) }
                        .tint(Palette.ink)
                        .accessibilityIdentifier("save")
                }
            }
        }
    }
}

/// The seven days as badges to switch on and off.
struct WeekdayPicker: View {
    @Environment(AppModel.self) private var model
    @Binding var weekdays: Set<Int>

    var body: some View {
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
                .buttonStyle(.press(0.88))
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

extension Binding where Value == Int {
    /// Minutes after midnight, as the date a time picker works with.
    func time(in calendar: Calendar) -> Binding<Date> {
        Binding<Date>(get: {
            calendar.date(bySettingHour: wrappedValue / 60, minute: wrappedValue % 60, second: 0, of: .now) ?? .now
        }, set: { date in
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            wrappedValue = (parts.hour ?? 7) * 60 + (parts.minute ?? 0)
        })
    }
}
