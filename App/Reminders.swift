import EventKit
import SwiftUI
import DawnlineCore

struct ReminderListInfo: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
}

/// Where reminders come from: Apple's Reminders, or samples in the interface tests.
protocol ReminderSource: Sendable {
    func hasAccess() async -> Bool
    /// Asks the person the first time. Afterwards iOS answers for them.
    func askForAccess() async -> Bool
    func lists() async -> [ReminderListInfo]
    /// Every open reminder, and the finished ones Dawnline already knows. Nil when they can't be read.
    func reminders(hiding lists: Set<String>, known: [String]) async -> [RemoteReminder]?
    func apply(_ change: ReminderChange) async throws
}

actor AppleReminders: ReminderSource {
    private let store = EKEventStore()

    func hasAccess() -> Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }

    func askForAccess() async -> Bool {
        await withCheckedContinuation { answer in
            store.requestFullAccessToReminders { @Sendable granted, _ in answer.resume(returning: granted) }
        }
    }

    func lists() -> [ReminderListInfo] {
        guard hasAccess() else { return [] }
        return store.calendars(for: .reminder).map { ReminderListInfo(id: $0.calendarIdentifier, name: $0.title) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func reminders(hiding lists: Set<String>, known: [String]) async -> [RemoteReminder]? {
        guard hasAccess() else { return nil }
        let all = store.calendars(for: .reminder)
        // None at all: iCloud is signed out or still loading. Taking that for "everything was deleted" would lose icons and colours.
        guard !all.isEmpty else { return nil }
        let shown = all.filter { !lists.contains($0.calendarIdentifier) }
        // Without a list, EventKit would search all of them.
        guard !shown.isEmpty else { return [] }
        let search = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: shown)
        let open: [RemoteReminder]? = await withCheckedContinuation { answer in
            store.fetchReminders(matching: search) { @Sendable found in answer.resume(returning: found?.map(Self.read)) }
        }
        guard let open else { return nil }
        let openIDs = Set(open.map(\.id))
        let finished = known.filter { !openIDs.contains($0) }.compactMap { find($0) }.filter { !lists.contains($0.calendar?.calendarIdentifier ?? "") }
        return open + finished.map(Self.read)
    }

    func apply(_ change: ReminderChange) throws {
        switch change {
        case .delete(let id):
            if let reminder = find(id) { try store.remove(reminder, commit: true) }
        case .update(let old, let new):
            guard let id = new.reminderID, let reminder = find(id) else { return }
            Self.write(new, over: old, to: reminder)
            try store.save(reminder, commit: true)
        }
    }

    private func find(_ id: String) -> EKReminder? { store.calendarItem(withIdentifier: id) as? EKReminder }

    // MARK: Between EventKit and Dawnline

    private static var calendar: Calendar { Calendar(identifier: .gregorian) }

    static func read(_ reminder: EKReminder) -> RemoteReminder {
        let parts = reminder.dueDateComponents
        let rule = reminder.recurrenceRules?.first, repeats = Self.repeats(rule)
        var extras: Set<RemoteReminder.Extra> = []
        if rule != nil, repeats == .never || rule?.recurrenceEnd != nil { extras.insert(.repeats) }
        if (reminder.alarms ?? []).contains(where: { $0.structuredLocation != nil }) { extras.insert(.place) }
        return RemoteReminder(
            id: reminder.calendarItemIdentifier, listID: reminder.calendar?.calendarIdentifier, listName: reminder.calendar?.title ?? "", title: reminder.title ?? "", notes: reminder.notes ?? "",
            due: parts.flatMap { calendar.date(from: $0) }, hasTime: parts?.hour != nil, reminds: !(reminder.alarms ?? []).isEmpty,
            repeats: repeats, priority: priority(reminder.priority),
            completedAt: reminder.isCompleted ? reminder.completionDate ?? .now : nil, extras: extras
        )
    }

    /// Only touches what was changed, so details Dawnline does not know, such as a place or "every two weeks", stay as they are.
    static func write(_ new: TodoItem, over old: TodoItem, to reminder: EKReminder) {
        if new.title != old.title { reminder.title = new.title }
        if new.notes != old.notes { reminder.notes = new.notes.isEmpty ? nil : new.notes }
        if new.priority != old.priority { reminder.priority = [0, 9, 5, 1][new.priority.rawValue] }
        let moved = new.due != old.due || new.hasTime != old.hasTime
        if moved {
            let parts: Set<Calendar.Component> = new.hasTime ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
            reminder.dueDateComponents = new.due.map { calendar.dateComponents(parts, from: $0) }
        }
        if moved || new.reminds != old.reminds {
            for alarm in reminder.alarms ?? [] where alarm.structuredLocation == nil { reminder.removeAlarm(alarm) }
            if new.reminds, let due = new.due, let date = new.reminderDate(for: due, calendar: calendar) { reminder.addAlarm(EKAlarm(absoluteDate: date)) }
        }
        if new.repeats != old.repeats || new.due == nil { reminder.recurrenceRules = rule(new.repeats).map { [$0] } }
        if new.isDone != old.isDone { reminder.isCompleted = new.isDone }
    }

    private static func priority(_ value: Int) -> Priority {
        switch value {
        case 1...4: .high
        case 5: .medium
        case 6...9: .low
        default: .none
        }
    }

    private static let workdays: [EKWeekday] = [.monday, .tuesday, .wednesday, .thursday, .friday]

    /// A rule Dawnline has no name for shows as not repeating. Reminders still repeats it.
    private static func repeats(_ rule: EKRecurrenceRule?) -> Repeat {
        guard let rule, rule.interval == 1 else { return .never }
        let days = Set((rule.daysOfTheWeek ?? []).map(\.dayOfTheWeek))
        switch rule.frequency {
        case .daily: return .daily
        case .weekly: return days == Set(workdays) ? .weekdays : days.count <= 1 ? .weekly : .never
        case .monthly: return days.isEmpty && (rule.daysOfTheMonth ?? []).count <= 1 ? .monthly : .never
        default: return .never
        }
    }

    private static func rule(_ repeats: Repeat) -> EKRecurrenceRule? {
        switch repeats {
        case .never: nil
        case .daily: EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)
        case .weekdays: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: workdays.map { EKRecurrenceDayOfWeek($0) }, daysOfTheMonth: nil,
                                         monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil)
        case .weekly: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)
        case .monthly: EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil)
        }
    }
}

// MARK: Settings

struct RemindersPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var lists: [ReminderListInfo] = []
    @State private var isCopying = false

    var body: some View {
        Form {
            Section {
                Toggle("Sync with Reminders", isOn: Binding(get: { model.data.reminders.isOn }, set: { on in Task { await model.setReminders(on: on) } }))
                    .accessibilityIdentifier("syncReminders")
            } footer: {
                Text("Your reminders show up in To-do, each list as a folder. What you tick, change or delete here changes in Reminders too. To-dos you add in Dawnline stay in Dawnline.")
            }
            if model.remindersBlocked {
                Section {
                    Button("Allow access to Reminders") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                } footer: {
                    Text("Dawnline is not allowed to see your reminders. Turn on Reminders for Dawnline in the Settings app.")
                }
            }
            Section {
                Button("Copy my reminders", systemImage: "square.and.arrow.down.on.square") { isCopying = true }.accessibilityIdentifier("copyReminders")
            } footer: {
                Text("To use only Dawnline from now on. Your open reminders become to-dos of its own, with their dates and folders. Nothing is deleted from Reminders.")
            }
            if model.data.reminders.isOn, !lists.isEmpty {
                Section("Lists to show") {
                    ForEach(lists) { list in
                        Toggle(isOn: shows(list)) { Label(list.name, systemImage: IconCatalog.match(list.name) ?? "folder.fill") }
                    }
                }
            }
        }
        .animation(.smooth, value: model.data.reminders.isOn)
        .animation(.smooth, value: lists)
        .animation(.smooth, value: model.remindersBlocked)
        .sheet(isPresented: $isCopying) { CopyRemindersSheet() }
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.data.reminders.isOn) { lists = await model.reminderLists() }
    }

    private func shows(_ list: ReminderListInfo) -> Binding<Bool> {
        Binding(get: { !model.data.reminders.hiddenLists.contains(list.id) }, set: { on in
            model.change { if on { $0.reminders.hiddenLists.remove(list.id) } else { $0.reminders.hiddenLists.insert(list.id) } }
            Task { await model.syncReminders() }
        })
    }
}

// MARK: Copying

private struct CopyRemindersSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var step = Step.looking
    @State private var chosen: Set<String> = []
    @State private var isWorking = false

    private enum Step: Equatable {
        case looking, blocked, failed
        case choosing([RemoteReminder])
        case done([RemoteReminder])
    }

    private struct ReminderList: Identifiable {
        let id: String
        let name: String
        let count: Int
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .looking: ProgressView("Looking at your reminders").frame(maxWidth: .infinity, maxHeight: .infinity)
                case .blocked:
                    ContentUnavailableView {
                        Label("No access to Reminders", systemImage: "lock.fill")
                    } description: {
                        Text("Turn on Reminders for Dawnline in the Settings app, then try again.")
                    } actions: {
                        Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(.glass)
                    }
                case .failed:
                    ContentUnavailableView {
                        Label("Reminders did not answer", systemImage: "exclamationmark.bubble.fill")
                    } description: {
                        Text("Nothing was copied.")
                    } actions: {
                        Button("Try again") { Task { await look() } }.buttonStyle(.glass)
                    }
                case .choosing(let found) where found.isEmpty:
                    ContentUnavailableView("Nothing to copy", systemImage: "checkmark.circle.fill",
                                           description: Text(model.data.reminders.copied.isEmpty ? "There are no open reminders." : "Everything open in Reminders was copied before."))
                case .choosing(let found): choosing(found)
                case .done(let copied): done(copied)
                }
            }
            .transition(.blurReplace)
            .dawnPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isDone { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Palette.ink) } }
            }
        }
        .interactiveDismissDisabled(isWorking)
        .sensoryFeedback(.success, trigger: isDone)
        .task { await look() }
    }

    private var isDone: Bool { if case .done = step { true } else { false } }

    private func look() async {
        withAnimation(.smooth) { step = .looking }
        let found = await model.openReminders()
        withAnimation(.smooth) {
            switch found {
            case .blocked: step = .blocked
            case .failed: step = .failed
            case .found(let reminders):
                chosen = Set(reminders.map(\.listID)).subtracting(model.data.reminders.hiddenLists)
                step = .choosing(reminders)
            }
        }
    }

    private func copy() {
        isWorking = true
        Task {
            let copied = await model.copyReminders(from: chosen)
            isWorking = false
            withAnimation(.smooth) { step = copied.map(Step.done) ?? .failed }
        }
    }

    private func lists(_ found: [RemoteReminder]) -> [ReminderList] {
        Dictionary(grouping: found, by: \.listID).map { ReminderList(id: $0.key, name: $0.value[0].listName, count: $0.value.count) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func count(_ number: Int) -> String { number == 1 ? "1 reminder" : "\(number) reminders" }

    private func title(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 44)).foregroundStyle(Palette.tick).symbolEffect(.bounce, value: isDone).accessibilityHidden(true)
            Text(title).font(.title.bold()).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Text(text).foregroundStyle(Palette.soft)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        // The last step has no close button above it.
        .padding(.top, isDone ? 56 : 8)
    }

    private func choosing(_ found: [RemoteReminder]) -> some View {
        let lists = lists(found), picked = found.count { chosen.contains($0.listID) }
        return ScrollView {
            VStack(spacing: 24) {
                title("square.and.arrow.down.on.square.fill", "Copy my reminders", "Each list becomes a folder in To-do.")
                VStack(spacing: 3) {
                    ForEach(Array(lists.enumerated()), id: \.element.id) { index, list in
                        Toggle(isOn: Binding(get: { chosen.contains(list.id) }, set: { if $0 { chosen.insert(list.id) } else { chosen.remove(list.id) } })) {
                            HStack(spacing: 14) {
                                Image(systemName: IconCatalog.match(list.name) ?? "folder.fill").foregroundStyle(Palette.tick).frame(width: 28).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(list.name).foregroundStyle(Palette.ink)
                                    Text(count(list.count)).font(.subheadline).foregroundStyle(Palette.soft)
                                }
                            }
                        }
                        .accessibilityIdentifier("copy-\(list.name)")
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .frame(minHeight: 60)
                        .tile(index, of: lists.count)
                    }
                }
                if model.data.reminders.isOn {
                    Text("Syncing with Reminders turns off, because Dawnline then has its own copy. To-dos from lists you leave out are only in Reminders again.")
                        .font(.subheadline).foregroundStyle(Palette.soft).padding(.horizontal, 18).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: copy) {
                Text(picked == 0 ? "Choose a list" : "Copy \(count(picked))").contentTransition(.numericText(value: Double(picked)))
            }
            .buttonStyle(MorphButtonStyle())
            .disabled(picked == 0 || isWorking)
            .opacity(picked == 0 || isWorking ? 0.4 : 1)
            .animation(.smooth(duration: 0.3), value: picked)
            .accessibilityIdentifier("copyNow")
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .sensoryFeedback(.selection, trigger: chosen)
    }

    private func done(_ copied: [RemoteReminder]) -> some View {
        let special = copied.filter { !$0.extras.isEmpty }
        return ScrollView {
            VStack(spacing: 24) {
                title("checkmark.circle.fill", "\(count(copied.count)) copied", "They are in To-do now, and Dawnline reminds you of them.")
                if !special.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Have a look at these").sectionTitle().padding(.horizontal, 18)
                        VStack(spacing: 3) {
                            ForEach(Array(special.enumerated()), id: \.element.id) { index, reminder in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(reminder.title).foregroundStyle(Palette.ink)
                                    Text(RemoteReminder.Extra.allCases.filter(reminder.extras.contains).map(\.text).joined(separator: " ")).font(.subheadline).foregroundStyle(Palette.soft)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 12)
                                .tile(index, of: special.count)
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
                Text("Reminders still has them too, and also reminds you. To hear it only once, turn off notifications for Reminders in the Settings app.")
                    .font(.subheadline).foregroundStyle(Palette.soft).padding(.horizontal, 18).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Done") { dismiss() }.buttonStyle(MorphButtonStyle()).accessibilityIdentifier("copyDone").padding(.horizontal, 20).padding(.vertical, 10).background(.bar)
        }
    }
}

private extension RemoteReminder.Extra {
    var text: String {
        switch self {
        case .repeats: "Repeats in a way Dawnline can't. Check its repeat."
        case .place: "Rang at a place. Dawnline only reminds at a time."
        }
    }
}
