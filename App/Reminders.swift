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
        let shown = store.calendars(for: .reminder).filter { !lists.contains($0.calendarIdentifier) }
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
        return RemoteReminder(
            id: reminder.calendarItemIdentifier, listName: reminder.calendar?.title ?? "", title: reminder.title ?? "", notes: reminder.notes ?? "",
            due: parts.flatMap { calendar.date(from: $0) }, hasTime: parts?.hour != nil, reminds: !(reminder.alarms ?? []).isEmpty,
            repeats: repeats(reminder.recurrenceRules?.first), priority: priority(reminder.priority),
            completedAt: reminder.isCompleted ? reminder.completionDate ?? .now : nil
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
            if model.data.reminders.isOn, !lists.isEmpty {
                Section("Lists to show") {
                    ForEach(lists) { list in
                        Toggle(isOn: shows(list)) { Label(list.name, systemImage: IconCatalog.match(list.name) ?? "folder.fill") }
                    }
                }
            }
        }
        .animation(.smooth, value: model.data.reminders.isOn)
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
