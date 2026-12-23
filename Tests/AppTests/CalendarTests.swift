import EventKit
import Testing
import DawnlineCore
@testable import Dawnline

/// Works on the simulator's own Calendar, in calendars made for the test.
@MainActor
@Suite(.serialized) struct CalendarTests {
    private struct NoAccess: Error {}
    @MainActor private final class Seen {
        var last = Date.now
        var count = 0
    }
    private let store = EKEventStore()
    private let today = Calendar.current.startOfDay(for: .now)
    private var days: DateInterval { DateInterval(start: today.addingTimeInterval(-30 * 86_400), end: today.addingTimeInterval(60 * 86_400)) }

    init() throws {
        // The build allows the app in before the tests.
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw NoAccess() }
        for calendar in store.calendars(for: .event) where calendar.title == "Dawnline" { try store.removeCalendar(calendar, commit: true) }
    }

    private func at(_ hour: Double, day: Int = 1) -> Date { today.addingTimeInterval(Double(day) * 86_400 + hour * 3600) }

    private func own(_ name: String, title: String, _ start: Date, isAllDay: Bool = false) -> OwnEvent {
        OwnEvent(link: "dawnline://todo/\(name)", title: title, notes: "", start: start, end: isAllDay ? start : start.addingTimeInterval(1800), isAllDay: isAllDay)
    }

    private func events(in id: String) -> [EKEvent] {
        store.reset()
        guard let calendar = store.calendar(withIdentifier: id) else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: days.start, end: days.end, calendars: [calendar])).sorted { $0.startDate < $1.startDate }
    }

    private func addByHand(_ title: String, to calendar: EKCalendar, at start: Date) throws {
        let event = EKEvent(eventStore: store)
        event.title = title
        event.calendar = calendar
        event.startDate = start
        event.endDate = start.addingTimeInterval(1800)
        try store.save(event, span: .thisEvent, commit: true)
    }

    @Test func readsEventsAndHidesCalendars() async throws {
        let work = EKCalendar(for: .event, eventStore: store)
        work.title = "Dawnline test work"
        work.source = try #require(store.defaultCalendarForNewEvents?.source ?? store.sources.first { $0.sourceType == .local })
        try store.saveCalendar(work, commit: true)
        defer { try? store.removeCalendar(work, commit: true) }
        try addByHand("Standup", to: work, at: at(9))
        let apple = AppleCalendar()
        let found = await apple.events(in: days, hiding: [])
        let standup = try #require(found.first { $0.title == "Standup" })
        #expect(standup.start == at(9))
        #expect(!standup.isAllDay)
        let calendars = await apple.calendars()
        #expect(calendars.contains { $0.name == "Dawnline test work" })
        let rest = await apple.events(in: days, hiding: [work.calendarIdentifier])
        #expect(!rest.contains { $0.title == "Standup" })
    }

    @Test func keepsItsOwnCalendarExactAndLeavesTheRest() async throws {
        let apple = AppleCalendar()
        let first = [own("A", title: "Dentist", at(9)), own("B", title: "Rent", at(0, day: 2), isAllDay: true)]
        let made = try await apple.write(first, to: nil, within: days)
        let id = try #require(made)
        #expect(events(in: id).map(\.title) == ["Dentist", "Rent"])
        #expect(events(in: id).last?.isAllDay == true)
        let identifiers = events(in: id).map(\.eventIdentifier)

        // The same again changes nothing.
        let again = try await apple.write(first, to: id, within: days)
        #expect(again == id)
        #expect(events(in: id).map(\.eventIdentifier) == identifiers)

        // One moved and renamed, one gone, one new, and one the person put in there.
        let calendar = try #require(store.calendar(withIdentifier: id))
        try addByHand("Mine", to: calendar, at: at(20, day: 5))
        _ = try await apple.write([own("A", title: "Dentist downtown", at(10)), own("C", title: "Gym", at(18))], to: id, within: days)
        #expect(events(in: id).map(\.title) == ["Dentist downtown", "Gym", "Mine"])
        #expect(events(in: id).first?.startDate == at(10))

        // Switching off keeps what the person added. Without that, the calendar goes too.
        try await apple.removeOwn(id, within: days)
        #expect(events(in: id).map(\.title) == ["Mine"])
        let mine = try #require(events(in: id).first)
        try store.remove(mine, span: .thisEvent, commit: true)
        try await apple.removeOwn(id, within: days)
        store.reset()
        #expect(store.calendar(withIdentifier: id) == nil)
    }

    /// Dawnline sends its own notifications, so an alert of Calendar's is one too many.
    @Test func eventsHaveNoAlertOfTheirOwn() async throws {
        let apple = AppleCalendar(), wanted = [own("A", title: "Dentist", at(9))]
        let made = try await apple.write(wanted, to: nil, within: days)
        let id = try #require(made), event = try #require(events(in: id).first)
        #expect(!event.hasAlarms)
        event.addAlarm(EKAlarm(relativeOffset: 0))
        try store.save(event, span: .thisEvent, commit: true)
        #expect(events(in: id).first?.hasAlarms == true)
        _ = try await apple.write(wanted, to: id, within: days)
        #expect(events(in: id).map(\.title) == ["Dentist"])
        #expect(events(in: id).first?.hasAlarms == false)
        try await apple.removeOwn(id, within: days)
    }

    @Test func deletingTheCalendarSwitchesItOff() async throws {
        let model = AppModel(data: AppData(todos: [TodoItem(title: "Rent", due: today)]), reminders: SampleReminders())
        await model.setAddsTasks(true)
        #expect(model.problem == nil)
        let id = try #require(model.data.events.ownCalendar)
        #expect(events(in: id).map(\.title) == ["Rent"])

        let calendar = try #require(store.calendar(withIdentifier: id))
        try store.removeCalendar(calendar, commit: true)
        await model.updateCalendar(evenIfSame: true)
        #expect(!model.data.events.addsTasks)
        #expect(!store.calendars(for: .event).contains { $0.title == "Dawnline" })
    }

    /// Every change in Calendar makes the app look again. If looking counted as a change, it would never stop.
    @Test func lookingAgainIsNotAChange() async throws {
        let model = AppModel(data: AppData(todos: [TodoItem(title: "Rent", due: today)]), reminders: SampleReminders())
        await model.setAddsTasks(true)
        let seen = Seen()
        let watcher = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                seen.last = .now
                seen.count += 1
            }
        }
        defer { NotificationCenter.default.removeObserver(watcher) }
        // The news about the first write comes in first.
        for _ in 0..<50 where Date.now.timeIntervalSince(seen.last) < 2 { try await Task.sleep(for: .milliseconds(200)) }
        seen.count = 0
        await model.refreshCalendar()
        try await Task.sleep(for: .seconds(2))
        #expect(seen.count == 0)
        await model.setAddsTasks(false)
    }

    @Test func followsTheToDosUntilSwitchedOff() async throws {
        let model = AppModel(data: AppData(todos: [TodoItem(title: "Rent", due: today)]), reminders: SampleReminders())
        await model.setAddsTasks(true)
        let id = try #require(model.data.events.ownCalendar)
        model.change { $0.todos.append(TodoItem(title: "Dentist", due: at(9), hasTime: true)) }
        await model.updateCalendar()
        #expect(events(in: id).map(\.title) == ["Rent", "Dentist"])
        model.change { $0.todos[0].setDone(true, at: .now) }
        await model.updateCalendar()
        #expect(events(in: id).map(\.title) == ["Dentist"])

        await model.setAddsTasks(false)
        store.reset()
        #expect(store.calendar(withIdentifier: id) == nil)
        #expect(model.data.todos.count == 2)
    }
}
