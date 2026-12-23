import Foundation
import Testing
@testable import DawnlineCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Toronto")!
    return c
}()
private func at(_ hour: Int, _ minute: Int = 0, day: Int = 23) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}
private let window = DateInterval(start: at(0, day: 1), end: at(0, day: 31))

private func event(_ title: String, _ start: Date, _ end: Date, isAllDay: Bool = false) -> DayEvent {
    DayEvent(eventID: title, title: title, start: start, end: end, isAllDay: isAllDay)
}

@Suite struct DayEventTests {
    @Test func showsWhatIsLeftOfTodayInOrder() {
        let events = [
            event("Dinner", at(18), at(19)), event("Over", at(7), at(8)), event("Going on", at(8, 30), at(9, 30)), event("Tomorrow", at(9, day: 24), at(10, day: 24)),
            event("Birthday", at(0), at(23, 59), isAllDay: true), event("Night shift", at(22, day: 22), at(10)), event("Yesterday", at(0, day: 22), at(0), isAllDay: true)
        ]
        #expect(events.left(at: at(9), calendar: calendar).map(\.title) == ["Birthday", "Night shift", "Going on", "Dinner"])
    }

    @Test func anEventLeavesTheMomentItEnds() {
        let events = [event("Call", at(8), at(9))]
        #expect(events.left(at: at(8, 59), calendar: calendar).count == 1)
        #expect(events.left(at: at(9), calendar: calendar).isEmpty)
    }

    @Test func warnsOnlyAboutEventsTheRoutineRunsInto() {
        let events = [event("Later", at(9, 25), at(10)), event("Meeting", at(9, 20), at(10)), event("Going on", at(8), at(12)), event("Holiday", at(0), at(23), isAllDay: true)]
        #expect(events.firstClash(startingAt: at(9), minutes: 30)?.title == "Meeting")
        #expect(events.firstClash(startingAt: at(9), minutes: 20) == nil)
        #expect(events.firstClash(startingAt: at(9), minutes: 0) == nil)
    }

    @Test func theSameRepeatingEventTwiceADayStaysTwoRows() {
        let a = event("Pills", at(8), at(8, 5)), b = event("Pills", at(20), at(20, 5))
        #expect(a.id != b.id)
    }
}

@Suite struct OwnEventTests {
    @Test func onlyOpenToDosWithADateGoIn() {
        var done = TodoItem(title: "Done", due: at(0))
        done.setDone(true, at: at(8))
        var reminder = TodoItem(title: "From Reminders", due: at(0))
        reminder.reminderID = "1"
        let data = AppData(todos: [
            TodoItem(title: "Dentist", notes: "Bring card", due: at(14, 30), hasTime: true), TodoItem(title: "Rent", due: at(11)),
            TodoItem(title: "Someday"), done, reminder, TodoItem(title: "Far away", due: at(9, day: 23).addingTimeInterval(90 * 86_400))
        ])
        let events = data.eventsForCalendar(now: at(9), calendar: calendar, within: window)
        #expect(events.map(\.title) == ["Dentist", "Rent"])
        #expect(events[0].start == at(14, 30))
        #expect(events[0].end == at(15))
        #expect(events[0].notes == "Bring card")
        #expect(events[1].isAllDay)
        #expect(events[1].start == at(0))
        #expect(events[0].link == "dawnline://todo/\(data.todos[0].id.uuidString)")
    }

    @Test func morningsGoInOnTheirDaysWhenTheReminderIsOn() {
        // Wednesday and Friday.
        let stretch = RoutineTask(name: "Stretch", symbol: "s", minutes: 5, weekdays: [4, 6]), shower = RoutineTask(name: "Shower", symbol: "s", minutes: 10, weekdays: [4])
        var data = AppData(tasks: [stretch, shower], morning: MorningSettings(minutes: 6 * 60 + 45))
        #expect(data.eventsForCalendar(now: at(9), calendar: calendar, within: window).isEmpty)
        data.morning.reminds = true
        let events = data.eventsForCalendar(now: at(9), calendar: calendar, within: window)
        #expect(events.count == 4)
        #expect(events[0].start == at(6, 45))
        #expect(events[0].end == at(7, 1), "with a minute of cooldown between the two")
        #expect(events[0].notes == "Stretch, 5 min\nShower, 10 min")
        #expect(events[1].start == at(6, 45, day: 25))
        #expect(events[1].end == at(6, 50, day: 25))
        #expect(Set(events.map(\.link)).count == 4)
    }

    @Test func dataSavedBeforeTheCalendarStillOpens() throws {
        let encoded = try JSONEncoder().encode(AppData(todos: [TodoItem(title: "Rent")]))
        var old = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        old["events"] = nil
        let data = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(data.todos.map(\.title) == ["Rent"])
        #expect(!data.events.isOn)
        #expect(!data.events.addsTasks)
    }
}
