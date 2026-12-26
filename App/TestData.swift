import Foundation
import DawnlineCore

extension TestSupport {
    static func data() -> AppData {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-empty") || arguments.contains("-intro") {
            var data = AppData()
            data.hasSeenIntro = !arguments.contains("-intro")
            return data
        }
        let calendar = Calendar.current, now = Date.now, today = calendar.startOfDay(for: now)
        var data = AppData(tasks: RoutinePreset.all[1].makeTasks())
        data.hasSeenIntro = true
        data.setWater(ml: 500, on: now, calendar: calendar)

        var plants = TodoItem(title: "Water the plants", symbol: "leaf.fill", tint: .green, due: today, repeats: .weekly)
        plants.setDone(true, at: now)
        data.todos = [
            TodoItem(title: "Call the dentist", symbol: "phone.fill", tint: .blue, due: calendar.date(bySettingHour: 23, minute: 30, second: 0, of: now), hasTime: true, reminds: true),
            TodoItem(title: "Return the parcel", symbol: "shippingbox.fill", due: today, priority: .medium),
            plants,
            TodoItem(title: "Book the train", symbol: "calendar", tint: .violet, due: calendar.date(byAdding: .day, value: 1, to: today))
        ]
        data.lists = [TodoList(name: "Groceries", symbol: "basket.fill", tint: .green, entries: [
            ListEntry(title: "Oat milk", isDone: true), ListEntry(title: "Eggs", isDone: true), ListEntry(title: "Coffee"), ListEntry(title: "Bananas")
        ])]

        if arguments.contains("-folders") {
            let work = TodoFolder(name: "Work", symbol: "briefcase.fill", tint: .blue)
            let home = TodoFolder(name: "Home", symbol: "house.fill", tint: .green, isOpen: false)
            data.folders = [work, home]
            data.todos = [TodoItem(title: "Send the invoice", symbol: "banknote.fill", tint: .blue, due: today),
                          TodoItem(title: "Prepare slides", symbol: "play.rectangle.on.rectangle.fill", tint: .violet),
                          TodoItem(title: "Fix the lamp", symbol: "lamp.desk.fill", tint: .green), TodoItem(title: "Clean the oven", symbol: "oven.fill", tint: .green)]
            for index in data.todos.indices { data.todos[index].folderID = index < 2 ? work.id : home.id }
            data.lists[0].folderID = home.id
        }
        if arguments.contains("-upcoming") {
            let personal = TodoFolder(name: "Personal", symbol: "person.fill", tint: .blue)
            let trip = TodoFolder(name: "Vacation", symbol: "suitcase.fill", tint: .green)
            data.folders = [personal, trip]
            func add(_ title: String, _ symbol: String, _ tint: Tint, in folder: TodoFolder?, after days: Int?) {
                var item = TodoItem(title: title, symbol: symbol, tint: tint, due: days.flatMap { calendar.date(byAdding: .day, value: $0, to: today) })
                item.folderID = folder?.id
                data.todos.append(item)
            }
            add("Pay rent", "house.fill", .orange, in: personal, after: 2)
            add("Renew the passport", "person.text.rectangle.fill", .violet, in: personal, after: 45)
            add("Pack the bags", "suitcase.fill", .green, in: trip, after: 3)
            add("Find the passport", "magnifyingglass", .orange, in: trip, after: nil)
        }
        // Folders with a bit of everything: tasks, a list that is still empty, something for later, and nothing at all.
        if arguments.contains("-sorted") {
            let personal = TodoFolder(name: "Personal", symbol: "person.fill", tint: .orange)
            data.folders = [personal, TodoFolder(name: "Work", symbol: "briefcase.fill", tint: .orange, isOpen: false), TodoFolder(name: "Travel", symbol: "suitcase.fill", tint: .gray)]
            data.todos.removeAll { $0.title != "Call the dentist" && $0.title != "Return the parcel" }
            data.todos.append(TodoItem(title: "Renew the passport", symbol: "person.text.rectangle.fill", tint: .violet, due: calendar.date(byAdding: .day, value: 83, to: today)))
            data.lists = [TodoList(name: "Groceries", symbol: "cart.fill", tint: .orange),
                          TodoList(name: "Movies to watch", symbol: "film.fill", tint: .pink, entries: [ListEntry(title: "Interstellar", isDone: true), ListEntry(title: "Inside Out"), ListEntry(title: "The Martian")])]
            for index in data.todos.indices { data.todos[index].folderID = personal.id }
            data.lists[0].folderID = personal.id
            data.todos.append(TodoItem(title: "Water the plants", symbol: "leaf.fill", tint: .green, due: today))
            data.todos.append(TodoItem(title: "Book the train", symbol: "tram.fill", tint: .violet, due: calendar.date(byAdding: .day, value: 1, to: today)))
        }
        // Three quick tasks on their way, or one that is just about to end.
        if arguments.contains("-timers") {
            data.quick = [QuickTask(name: "Turn the pizza", symbol: "fork.knife", end: now.addingTimeInterval(48), now: now.addingTimeInterval(-312)),
                          QuickTask(name: "Call Mia back", end: now.addingTimeInterval(380), now: now.addingTimeInterval(-220)),
                          QuickTask(name: "Take out the laundry", end: now.addingTimeInterval(1661), reminders: [10, 20], now: now.addingTimeInterval(-139))]
        }
        // What was done today, yesterday and last week.
        if arguments.contains("-history") {
            for (name, minutes, ago, took) in [("Check the oven", 10, 40.0, nil), ("Call Mia back", 10, 95, 3), ("Take out the laundry", 45, 1500, 41), ("Water the plants", 5, 1530, nil), ("Breathe", 1, 8200, nil)] as [(String, Int, Double, Double?)] {
                let start = now.addingTimeInterval(-ago * 60), task = QuickTask(name: name, minutes: minutes, now: start)
                data.save(task)
                if let took { data.finishQuick(task.id, now: start.addingTimeInterval(took * 60)) }
            }
            _ = data.refresh(now: now, calendar: calendar)
        }
        if arguments.contains("-ending") { data.quick = [QuickTask(name: "Turn the pizza", symbol: "fork.knife", end: now.addingTimeInterval(24), now: now.addingTimeInterval(-276))] }
        // Someone who plans a lot: ten folders, sixty to-dos for later.
        if arguments.contains("-busy") {
            let symbols = ["person.fill", "briefcase.fill", "suitcase.fill", "house.fill", "heart.fill", "book.fill", "car.fill", "gift.fill", "leaf.fill", "music.note"]
            for (place, symbol) in symbols.enumerated() {
                let folder = TodoFolder(name: "Folder \(place + 1)", symbol: symbol, tint: Tint.allCases[place % Tint.allCases.count], isOpen: place < 2)
                data.folders.append(folder)
                for step in 0..<6 {
                    var item = TodoItem(title: "Plan \(step + 1)", symbol: symbol, tint: folder.tint, due: calendar.date(byAdding: .day, value: 2 + place + step * step * 3, to: today))
                    item.folderID = folder.id
                    data.todos.append(item)
                }
            }
        }
        if arguments.contains("-bin") {
            data.todos += [TodoItem(title: "Old receipt", symbol: "receipt.fill"), TodoItem(title: "Cancel the gym", symbol: "dumbbell.fill", tint: .pink)]
            for (index, item) in data.todos.suffix(2).enumerated() { data.throwAway(item.id, at: calendar.date(byAdding: .day, value: index * 8 - 10, to: now) ?? now) }
        }

        if arguments.contains("-profiles") {
            let work = RoutineProfile(name: "Work", symbol: "briefcase.fill")
            data.save(work)
            data.add(RoutinePreset.all[0], replacing: false, to: work.id)
        }
        // A gym in the afternoon and an evening besides the morning. "-morningDone" has the first one done.
        if arguments.contains("-routines") {
            data.morning = MorningSettings(minutes: 7 * 60, reminds: true)
            let evening = DayRoutine(name: "Evening", symbol: "moon.stars.fill", minutes: 21 * 60 + 30), gym = DayRoutine(name: "Gym", symbol: "dumbbell.fill", minutes: 17 * 60 + 30)
            data.save(evening)
            data.save(gym)
            data.add(RoutinePreset.all.first { $0.id == "evening" } ?? RoutinePreset.all[0], replacing: false, to: evening.id)
            data.add(RoutinePreset.all.first { $0.id == "gym" } ?? RoutinePreset.all[0], replacing: false, to: gym.id)
            if arguments.contains("-untimed") {
                data.morning.reminds = false
                for index in data.moreRoutines.indices { data.moreRoutines[index].minutes = nil }
            }
            if arguments.contains("-morningDone") { data.routineResults = [data.finishedForToday(RoutineProfile.mainID, at: now, calendar: calendar)] }
        }
        // Opened a moment after the start time.
        if arguments.contains("-morning") {
            let parts = calendar.dateComponents([.hour, .minute], from: now)
            data.morning = MorningSettings(minutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0), reminds: true, repeats: true, startsOnOpen: true)
        }
        // The start time is off and two minutes away, and an earlier one was answered today.
        if arguments.contains("-notify") {
            let soon = calendar.dateComponents([.hour, .minute], from: now.addingTimeInterval(150))
            data.morning = MorningSettings(minutes: (soon.hour ?? 0) * 60 + (soon.minute ?? 0))
            data.morning.lastAnswer = now
        }

        if arguments.contains("-classic") { data.look = .classic }
        if arguments.contains("-ink") { data.look = .ink }
        if arguments.contains("-atNight") { data.linesAtNight = true }
        if arguments.contains("-gold") { (data.look, data.inkTone) = (.ink, .gold) }
        // "-glass 1" starts with dark glass, "-glass -1" with clear glass.
        if let place = arguments.firstIndex(of: "-glass"), let level = arguments.dropFirst(place + 1).first.flatMap(Double.init) { data.glass = level }
        // Three short tasks with four seconds between them, to see all of a routine.
        if arguments.contains("-short") {
            data.tasks = [RoutineTask(name: "Make the bed", symbol: "bed.double.fill", minutes: 1), RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 1),
                          RoutineTask(name: "Breakfast", symbol: "fork.knife", minutes: 2)]
            data.running.cooldown = 4
        }
        // Two tasks of a minute and nothing in between, so that the light goes all the way in two minutes.
        if arguments.contains("-quick") {
            data.tasks = [RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 1), RoutineTask(name: "Breakfast", symbol: "fork.knife", minutes: 1)]
            data.running.cooldown = 0
        }
        // A shower that ends by itself, with something after it.
        if arguments.contains("-handsFree") {
            data.tasks = [RoutineTask(name: "Shower", symbol: "shower.fill", minutes: 10), RoutineTask(name: "Get dressed", symbol: "tshirt.fill", minutes: 5)]
            data.tasks[0].isHandsFree = true
            if arguments.contains("-teeth") {
                data.tasks[0] = RoutineTask(name: "Brush teeth", symbol: "mouth.fill", minutes: 3)
                data.tasks[0].isHandsFree = true
            }
            // With another one before it, and a short cooldown.
            if arguments.contains("-before") {
                data.tasks.insert(RoutineTask(name: "Stretch", symbol: "figure.flexibility", minutes: 5), at: 0)
                data.tasks[0].cooldown = 10
            }
        }
        // Three to-dos and nothing else.
        if arguments.contains("-few") {
            data.todos = Array(data.todos.prefix(2)) + [TodoItem(title: "Buy flowers", symbol: "camera.macro", tint: .pink)]
            data.lists = []
        }
        // A day with a lot behind it, so that the page is longer than the screen.
        if arguments.contains("-finished") {
            data.todos += (1...14).map { step in
                var item = TodoItem(title: "Finished \(step)", tint: Tint.allCases[step % Tint.allCases.count])
                item.setDone(true, at: now.addingTimeInterval(Double(-step)))
                return item
            }
        }
        if arguments.contains("-onePage") { data.editStyle = .page }
        // Seven and a half minutes into a task of ten, or that was how long it took.
        if arguments.contains("-tracking") || arguments.contains("-tracked") {
            let skincare = RoutineTask(name: "Skincare", symbol: IconCatalog.match("Skincare") ?? "sun.max.fill", minutes: 10)
            data.tasks.insert(skincare, at: 1)
            data.startTrack(of: skincare.id, now: now.addingTimeInterval(-448))
            if arguments.contains("-tracked") { data.finishTrack(now: now.addingTimeInterval(4)) }
        }
        // "-corners leaf" starts in that style.
        if let place = arguments.firstIndex(of: "-corners"), let style = arguments.dropFirst(place + 1).first.flatMap(CornerStyle.init) { data.corners = style }

        if let level {
            let day = data.finishedForToday(at: now, calendar: calendar).day
            data.journey = Journey(xp: (Journey.xp(toReach: level) + Journey.xp(toReach: level + 1)) / 2, streak: 6, day: day, paid: [.tasks: 24, .todos: 6, .streak: 10])
            // Two XP before the next level.
            if arguments.contains("-almost") { data.journey = Journey(xp: Journey.xp(toReach: level + 1) - 2, streak: 6, day: day, paid: [.tasks: 24]) }
            data.journey.sawDawn = !arguments.contains("-dawn")
            // Two finished crystals and five small ones.
            if arguments.contains("-suns") { data.journey = Journey(xp: Journey.xp(toReach: 50) + Journey.xpForRay * 29 + 700, streak: 6, day: day, paid: [.tasks: 60, .todos: 15]) }
            if arguments.contains("-suns") { data.journey.sawDawn = true }
        }

        if arguments.contains("-done") {
            data.routineResults = [data.finishedForToday(at: now, calendar: calendar)]
        }

        // Twenty tasks, short and long.
        if arguments.contains("-long") { data.tasks = (0..<20).map { step in RoutineTask(name: "Step \(step + 1)", symbol: data.tasks[step % data.tasks.count].symbol, minutes: [1, 5, 15, 2][step % 4]) } }

        // It was started by day, whatever the hour is by now.
        if arguments.contains("-sinceNoon") { data.morning.lastStart = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now) }
        if arguments.contains("-running"), let first = data.tasks.first {
            // A minute of water and one of cooldown, then 2:41 left of a five minute stretch.
            // With "-patient" the stretch has 45 minutes and every cooldown five, so nothing runs out while a slow Mac deals with a tap.
            let isPatient = arguments.contains("-patient"), begin = now.addingTimeInterval(isPatient ? -499 : -259)
            if isPatient { data.tasks[1].minutes = 45 }
            data.run = RoutineRun(tasks: data.tasks, cooldown: isPatient ? 300 : 60, now: begin)
            data.run?.markDone(first.id, at: begin.addingTimeInterval(60))
            data.run?.catchUp(to: now)
        }
        // A whole routine in three minutes, that began a moment ago.
        if arguments.contains("-brief") {
            data.tasks = [("Shower", 70), ("Get dressed", 50), ("Breakfast", 50)].map { name, seconds in
                var task = RoutineTask(name: name, symbol: IconCatalog.match(name) ?? "sun.max.fill", minutes: 1)
                task.length = seconds
                return task
            }
            data.run = RoutineRun(tasks: data.tasks, cooldown: 10, now: now)
        }
        if arguments.contains("-water") { data.run = RoutineRun(tasks: data.tasks, cooldown: 60, now: now.addingTimeInterval(-36)) }
        // Five seconds into the cooldown after a task that ran out of time. With "-last" it was the last one.
        if arguments.contains("-timeUp") {
            let tasks = arguments.contains("-last") ? Array(data.tasks.prefix(1)) : data.tasks
            data.run = RoutineRun(tasks: tasks, cooldown: 180, now: now.addingTimeInterval(-5 - (tasks.first?.duration ?? 0)))
            data.run?.catchUp(to: now)
        }
        // Six seconds left of the first task, and then a short cooldown.
        if arguments.contains("-ending") { data.run = RoutineRun(tasks: data.tasks, cooldown: 4, now: now.addingTimeInterval(-114)) }
        return data
    }
}

extension TestSupport {
    /// A pack to open right away, as if it was tapped in Messages. "-badPack" is a file that only looks like one.
    static func packFile() -> URL? {
        let arguments = ProcessInfo.processInfo.arguments
        guard isOn, arguments.contains("-pack") || arguments.contains("-badPack") else { return nil }
        let run = RoutinePreset.all.first { $0.id == "gym" }?.makeTasks() ?? [], rest = RoutinePreset.all.first { $0.id == "calm" }?.makeTasks() ?? []
        let pack = Pack(name: "Train and rest", about: "Three gym mornings a week, and quiet ones in between.", author: "Sam", symbol: "dumbbell.fill", tint: .green, routines: [
            Pack.Routine(name: "Gym day", symbol: "dumbbell.fill", weekdays: [2, 4, 6], start: 390, tasks: run),
            Pack.Routine(name: "Rest day", symbol: "leaf.fill", tasks: rest)
        ])
        guard arguments.contains("-badPack") else { return try? PackFile(pack: pack).write() }
        let file = URL.temporaryDirectory.appending(path: "Holiday.dawnline")
        try? Data("not a pack".utf8).write(to: file)
        return file
    }

    /// A small vault to connect in the interface tests, where no one can pick a folder. Nil in normal launches.
    static func vault() -> URL? {
        guard isOn else { return nil }
        let vault = URL.temporaryDirectory.appending(path: "Notes"), folder = vault.appending(path: VaultSync.folder)
        try? FileManager.default.removeItem(at: vault)
        try? FileManager.default.createDirectory(at: vault.appending(path: ".obsidian"), withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let tasks = "# Tasks\n\n- [ ] Buy a gift 🔼\n\n## School\n\n- [ ] Finish the essay\n- [ ] Return library books\n"
        try? Data(tasks.utf8).write(to: folder.appending(path: VaultSync.tasksNote))
        try? Data("- Stretch (5 min)\n- Feed the cat (3 min)\n".utf8).write(to: folder.appending(path: VaultSync.routineNote))
        return vault
    }
}

/// Stands in for Apple's Calendar in the interface tests.
actor SampleEvents: EventSource {
    func hasAccess() -> Bool { true }
    func askForAccess() -> Bool { true }
    func calendars() -> [CalendarInfo] { [CalendarInfo(id: "Family", name: "Family", colour: 0x34C759), CalendarInfo(id: "Work", name: "Work", colour: 0x007AFF)] }

    func events(in days: DateInterval, hiding calendars: Set<String>) -> [DayEvent] {
        // Twenty minutes from now, but never past midnight.
        let meeting = min(Date.now.addingTimeInterval(1200), days.end.addingTimeInterval(-60))
        let all = [
            ("Family", DayEvent(eventID: "1", title: "Mia's birthday", start: days.start, end: days.end, isAllDay: true, colour: 0x34C759)),
            ("Work", DayEvent(eventID: "2", title: "Team meeting", start: meeting, end: meeting.addingTimeInterval(1800), colour: 0x007AFF))
        ]
        return all.filter { !calendars.contains($0.0) }.map(\.1)
    }

    func write(_ events: [OwnEvent], to calendar: String?, within days: DateInterval) -> String? { "Dawnline" }
    func removeOwn(_ calendar: String, within days: DateInterval) {}
}

/// Stands in for Apple's Reminders in the interface tests.
actor SampleReminders: ReminderSource {
    private var stored = [
        RemoteReminder(id: "1", listName: "Groceries", title: "Buy milk"), RemoteReminder(id: "2", listName: "Groceries", title: "Buy bread"),
        RemoteReminder(id: "3", listName: "Family", title: "Call grandma", due: .now, priority: .high),
        RemoteReminder(id: "4", listName: "Family", title: "Water grandpa's plants", due: .now.addingTimeInterval(86400 * 3), extras: [.repeats])
    ]

    func hasAccess() -> Bool { true }
    func askForAccess() -> Bool { true }
    func lists() -> [ReminderListInfo] { [ReminderListInfo(id: "Family", name: "Family"), ReminderListInfo(id: "Groceries", name: "Groceries")] }
    func reminders(hiding lists: Set<String>, known: [String]) -> [RemoteReminder]? { stored.filter { !lists.contains($0.listName) } }

    func apply(_ change: ReminderChange) {
        switch change {
        case .delete(let id): stored.removeAll { $0.id == id }
        case .update(_, let new):
            guard let index = stored.firstIndex(where: { $0.id == new.reminderID }) else { return }
            stored[index].title = new.title
            stored[index].completedAt = new.completedAt
        }
    }
}
