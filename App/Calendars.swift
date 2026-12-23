import EventKit
import SwiftUI
import DawnlineCore

struct CalendarInfo: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let colour: UInt32
}

/// Where events come from: Apple's Calendar, or samples in the interface tests.
protocol EventSource: Sendable {
    func hasAccess() async -> Bool
    /// Asks the person the first time. Afterwards iOS answers for them.
    func askForAccess() async -> Bool
    func calendars() async -> [CalendarInfo]
    func events(in days: DateInterval, hiding calendars: Set<String>) async -> [DayEvent]
    /// Makes Dawnline's own calendar hold exactly these, and returns its identifier. Without one, a calendar is made.
    /// Nil when the person deleted it.
    func write(_ events: [OwnEvent], to calendar: String?, within days: DateInterval) async throws -> String?
    /// Takes out what Dawnline put in, and the calendar itself when nothing else is in it.
    func removeOwn(_ calendar: String, within days: DateInterval) async throws
}

enum CalendarError: LocalizedError {
    case noAccount
    var errorDescription: String? { "This iPhone has no calendar account that Dawnline can add a calendar to. Switch on iCloud for Calendar and try again." }
}

/// Apple's Calendar. Google and Outlook calendars are in there too when they are on the iPhone.
actor AppleCalendar: EventSource {
    private var store = EKEventStore()
    /// Events whose alert was taken away since the app opened. Once is enough: were it to come back, this would never end.
    private var silenced: Set<String> = []

    func hasAccess() -> Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func askForAccess() async -> Bool {
        await withCheckedContinuation { answer in
            store.requestFullAccessToEvents { @Sendable granted, _ in answer.resume(returning: granted) }
        }
    }

    func calendars() -> [CalendarInfo] {
        guard hasAccess() else { return [] }
        return store.calendars(for: .event).map { CalendarInfo(id: $0.calendarIdentifier, name: $0.title, colour: Self.colour($0)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func events(in days: DateInterval, hiding hidden: Set<String>) -> [DayEvent] {
        guard hasAccess() else { return [] }
        let shown = store.calendars(for: .event).filter { !hidden.contains($0.calendarIdentifier) }
        // Without a calendar, EventKit would search all of them.
        guard !shown.isEmpty else { return [] }
        let search = store.predicateForEvents(withStart: days.start, end: days.end, calendars: shown)
        return store.events(matching: search).filter { event in
            let isDeclined = event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
            return event.status != .canceled && !isDeclined
        }
        .map { event in
            DayEvent(eventID: event.calendarItemIdentifier, title: event.title ?? "", start: event.startDate, end: event.endDate,
                     isAllDay: event.isAllDay, colour: Self.colour(event.calendar))
        }
    }

    // MARK: Dawnline's own calendar. No other calendar is ever written to.

    func write(_ events: [OwnEvent], to id: String?, within days: DateInterval) throws -> String? {
        // The old store can still show a calendar that was just deleted in Apple's app.
        store = EKEventStore()
        let known = id.flatMap { store.calendar(withIdentifier: $0) } ?? find(holding: events, within: days)
        // It was there before and is gone: the person deleted it.
        if known == nil, id != nil { return nil }
        let calendar = try known ?? make()
        do {
            var wanted = Dictionary(events.map { ($0.link, $0) }) { first, _ in first }
            for event in ownEvents(in: calendar, within: days) {
                // Not wanted any more, or in there twice.
                guard let link = event.url?.absoluteString, let new = wanted.removeValue(forKey: link) else {
                    try store.remove(event, span: .thisEvent, commit: false)
                    continue
                }
                if !matches(event, new) {
                    fill(event, with: new)
                    try store.save(event, span: .thisEvent, commit: false)
                }
            }
            for new in events where wanted.removeValue(forKey: new.link) != nil {
                let event = EKEvent(eventStore: store)
                event.calendar = calendar
                fill(event, with: new)
                try store.save(event, span: .thisEvent, commit: false)
            }
            try store.commit()
        } catch {
            store.reset()
            throw error
        }
        return calendar.calendarIdentifier
    }

    func removeOwn(_ id: String, within days: DateInterval) throws {
        store = EKEventStore()
        guard hasAccess(), let calendar = store.calendar(withIdentifier: id) else { return }
        do {
            for event in ownEvents(in: calendar, within: days) { try store.remove(event, span: .thisEvent, commit: false) }
            try store.commit()
            if isEmpty(calendar) { try store.removeCalendar(calendar, commit: true) }
        } catch {
            store.reset()
            throw error
        }
    }

    /// iCloud can give a calendar a new identifier. Then it is known by holding one of these to-dos.
    /// The name alone is not enough: another iPhone on the same account can have a Dawnline calendar with its own tasks.
    private func find(holding events: [OwnEvent], within days: DateInterval) -> EKCalendar? {
        let links = Set(events.map(\.link).filter { $0.hasPrefix("\(OwnEvent.scheme)todo/") })
        return store.calendars(for: .event).first { calendar in
            calendar.title == Self.name && calendar.allowsContentModifications
                && ownEvents(in: calendar, within: days).contains { links.contains($0.url?.absoluteString ?? "") }
        }
    }

    /// iCloud first, so the events reach the person's other devices. Google and Outlook do not let apps add calendars.
    private func make() throws -> EKCalendar {
        let preferred = store.defaultCalendarForNewEvents?.source
        let sources = store.sources.filter { $0.sourceType == .calDAV && $0.title == "iCloud" } + [preferred].compactMap(\.self)
            + store.sources.filter { $0.sourceType == .local }
        // By identifier, because starting over after a refusal makes the old objects unusable.
        for id in sources.filter({ $0.sourceType == .calDAV || $0.sourceType == .local }).map(\.sourceIdentifier) {
            guard let source = store.source(withIdentifier: id) else { continue }
            let calendar = EKCalendar(for: .event, eventStore: store)
            calendar.title = Self.name
            calendar.cgColor = UIColor(hex: 0xE8730C).cgColor
            calendar.source = source
            if (try? store.saveCalendar(calendar, commit: true)) != nil { return calendar }
            store.reset()
        }
        throw CalendarError.noAccount
    }

    private static let name = "Dawnline"

    private func ownEvents(in calendar: EKCalendar, within days: DateInterval) -> [EKEvent] {
        store.events(matching: store.predicateForEvents(withStart: days.start, end: days.end, calendars: [calendar]))
            .filter { $0.url?.absoluteString.hasPrefix(OwnEvent.scheme) ?? false }
    }

    /// Looks 12 years both ways, in steps because EventKit searches at most four years at once.
    private func isEmpty(_ calendar: EKCalendar) -> Bool {
        let step: TimeInterval = 3 * 365 * 86_400
        return (-4..<4).allSatisfy { index in
            let start = Date.now.addingTimeInterval(Double(index) * step)
            return store.events(matching: store.predicateForEvents(withStart: start, end: start.addingTimeInterval(step), calendars: [calendar])).isEmpty
        }
    }

    private func fill(_ event: EKEvent, with new: OwnEvent) {
        event.title = new.title
        event.notes = new.notes.isEmpty ? nil : new.notes
        event.url = URL(string: new.link)
        event.isAllDay = new.isAllDay
        event.startDate = new.start
        event.endDate = new.end
        // Dawnline sends the notification. Otherwise Calendar adds its default alert, and it looks like the reminder came from there.
        if event.hasAlarms {
            event.alarms = nil
            silenced.insert(new.link)
        }
    }

    private func matches(_ event: EKEvent, _ new: OwnEvent) -> Bool {
        guard event.title == new.title, event.notes ?? "" == new.notes, event.isAllDay == new.isAllDay,
              abs(event.startDate.timeIntervalSince(new.start)) < 1, !event.hasAlarms || silenced.contains(new.link) else { return false }
        // iOS chooses the end of an all-day event itself.
        return new.isAllDay || abs(event.endDate.timeIntervalSince(new.end)) < 1
    }

    private static func colour(_ calendar: EKCalendar?) -> UInt32 {
        guard let colour = calendar?.cgColor else { return 0x8E8E93 }
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        guard UIColor(cgColor: colour).getRed(&red, green: &green, blue: &blue, alpha: nil) else { return 0x8E8E93 }
        return [red, green, blue].reduce(0) { $0 << 8 | UInt32((min(1, max(0, $1)) * 255).rounded()) }
    }
}

// MARK: On the start screen

/// Today's events under the routine, with a word when the routine would run into one.
struct EventList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let events = model.events
        VStack(alignment: .leading, spacing: 10) {
            Text("Calendar").sectionTitle()
            VStack(spacing: 3) {
                ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                    row(event, index: index, count: events.count).transition(.settle(reduceMotion))
                }
            }
            if let clash = model.clash {
                Text("If you start now, \(name(clash)) begins before your routine ends.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.soft)
                    .padding(.horizontal, 14)
                    .contentTransition(.opacity)
                    .transition(.settle(reduceMotion))
            }
        }
    }

    private func name(_ event: DayEvent) -> String { event.title.isEmpty ? "an event" : event.title }

    private func row(_ event: DayEvent, index: Int, count: Int) -> some View {
        HStack(spacing: 14) {
            Capsule()
                .fill(Color(uiColor: UIColor(hex: event.colour)))
                .frame(width: 5)
                .padding(.vertical, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title.isEmpty ? "No title" : event.title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(time(event)).font(.subheadline).foregroundStyle(Palette.soft).monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .background(Palette.quiet.opacity(0.6), in: TileShape.make(index: index, count: count))
        .accessibilityElement(children: .combine)
    }

    private func time(_ event: DayEvent) -> String {
        if event.isAllDay { return "All day" }
        let clock = Date.FormatStyle(date: .omitted, time: .shortened)
        let startsToday = model.calendar.isDateInToday(event.start), endsToday = model.calendar.isDateInToday(event.end)
        switch (startsToday, endsToday) {
        case (true, true): return "\(event.start.formatted(clock)) – \(event.end.formatted(clock))"
        case (true, false): return "From \(event.start.formatted(clock))"
        case (false, true): return "Until \(event.end.formatted(clock))"
        case (false, false): return "All day"
        }
    }
}

// MARK: Settings

struct CalendarPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var calendars: [CalendarInfo] = []

    var body: some View {
        Form {
            Section {
                WaitingToggle("Show today's events", isOn: model.data.events.isOn) { await model.setEvents(on: $0) }
                    .accessibilityIdentifier("showEvents")
            } footer: {
                Text("Today's events show up under your routine. Google and Outlook calendars work too if they are on this iPhone.")
            }
            Section {
                WaitingToggle("Add my to-dos", isOn: model.data.events.addsTodos) { await model.setAdds(todos: $0, routine: model.data.events.addsRoutine) }
                    .accessibilityIdentifier("addTodos")
                WaitingToggle("Add my routine", isOn: model.data.events.addsRoutine) { await model.setAdds(todos: model.data.events.addsTodos, routine: $0) }
                    .accessibilityIdentifier("addRoutine")
            } footer: {
                Text("These go into a separate calendar named Dawnline: to-dos that have a date, and your routine once it has a start time. Your other calendars are never changed. Make changes in Dawnline: ones made in Calendar are replaced. Notifications come from Dawnline, not from Calendar.")
            }
            if model.eventsBlocked {
                Section {
                    Button("Allow access to Calendar") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                } footer: {
                    Text("Dawnline is not allowed to see your calendar. Give it full access to Calendars in the Settings app.")
                }
            }
            if model.data.events.isOn, !calendars.isEmpty {
                Section("Calendars to show") {
                    ForEach(calendars) { calendar in
                        Toggle(isOn: shows(calendar)) {
                            Label { Text(calendar.name) } icon: { Image(systemName: "circle.fill").foregroundStyle(Color(uiColor: UIColor(hex: calendar.colour))) }
                        }
                    }
                }
            }
        }
        .animation(.smooth, value: model.data.events.isOn)
        .animation(.smooth, value: model.eventsBlocked)
        .animation(.smooth, value: calendars.map(\.id))
        .navigationTitle("Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.data.events.isOn) { calendars = await model.calendarList() }
    }

    private func shows(_ calendar: CalendarInfo) -> Binding<Bool> {
        Binding(get: { !model.data.events.hiddenCalendars.contains(calendar.id) }, set: { on in
            model.change { if on { $0.events.hiddenCalendars.remove(calendar.id) } else { $0.events.hiddenCalendars.insert(calendar.id) } }
            Task { await model.loadEvents() }
        })
    }
}
