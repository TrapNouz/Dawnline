import AppIntents
import SwiftUI
import DawnlineCore

/// A short list that fits on one screen. Everything else is one tap further.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            PlainForm {
                NotificationsOff()
                Section {
                    row("Start time", "When you begin", "bell.fill", .orange, value: Text(model.data.morning.reminds ? model.timeText(startMinutes) : "Off")) { StartTimePage() }
                    row("Routine", "Routines, profiles and packs", "sunrise.fill", .orange) { RoutineSettings() }
                    row("Bin", "Deleted to-dos and lists", "trash.fill", .green, value: model.data.bin.isEmpty ? Text("Empty") : Text("\(model.data.bin.count)")) { BinPage().closesSettings() }
                }
                Section("Customize") {
                    row("Theme", "Look and motion", "circle.lefthalf.filled", .violet, value: Text(model.data.look.title)) { ThemePage().closesSettings() }
                    row("Corners", "Cards and buttons", "rectangle.grid.1x2.fill", .pink, value: Text(model.data.corners.title)) { CornerPage().closesSettings() }
                    row("Editing tasks", "Cards or one page", "rectangle.stack.fill", .orange, value: Text(model.data.editStyle.title)) { EditStylePage().closesSettings() }
                    row("App icon", "On your Home Screen", "app.fill", .blue, value: Text((AppIcon.current ?? .dawn).title)) { AppIconPage().closesSettings() }
                    row("Dynamic Island", "And on the Lock Screen", "platter.filled.top.iphone", .green, value: Text(model.data.live.showsTimers || model.data.live.showsLeft ? "On" : "Off")) { LivePage() }
                }
                Section {
                    row("Connections", "Your other apps", "link", .violet, value: Text(connections)) { ConnectionsPage() }
                    row("About", "Version and privacy", "info", .gray) { AboutPage() }
                }
            }
            // All of it fits on a normal iPhone without scrolling.
            .listSectionSpacing(18)
            .animation(.smooth, value: model.notificationsBlocked)
            .settingsPage("Settings")
        }
    }

    private var startMinutes: Int { model.todaysProfile.minutes ?? model.data.morning.minutes }

    private var connections: String {
        if model.eventsBlocked || model.remindersBlocked || model.vaultProblem != nil { return "Needs attention" }
        let count = [model.data.events.isOn || model.data.events.addsTasks, model.data.reminders.isOn, model.data.vault != nil].filter { $0 }.count
        return count == 0 ? "Off" : "\(count) on"
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ symbol: String, _ tint: Tint, value: Text? = nil, @ViewBuilder page: () -> some View) -> some View {
        NavigationLink(destination: page()) {
            HStack(spacing: 14) {
                Badge(symbol: symbol, size: 40, fill: tint.fill, ink: tint.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                    Text(detail).font(.subheadline).foregroundStyle(Palette.soft)
                }
                Spacer(minLength: 0)
                if let value { value.foregroundStyle(Palette.soft).multilineTextAlignment(.trailing) }
            }
            // A little lower than iOS makes them, so that all of them fit on one screen.
            .padding(.vertical, -4)
            .accessibilityElement(children: .combine)
        }
    }
}

private extension View {
    func settingsPage(_ title: LocalizedStringKey) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .closesSettings()
    }

    /// For the pages that are also shown elsewhere, or have a title of their own.
    func closesSettings() -> some View { toolbar { ToolbarItem(placement: .confirmationAction) { CloseButton() } } }
}

/// Closes the settings from any page, where `dismiss` would only go back.
private struct CloseButton: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Button { model.sheet = nil } label: { Label("Done", systemImage: "checkmark").foregroundStyle(Palette.onInk) }.tint(Palette.ink)
    }
}

/// Only there when notifications can't come through.
private struct NotificationsOff: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        if model.notificationsBlocked {
            Section {
                Button("Turn on notifications") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            } footer: {
                Text("Notifications are off for Dawnline, so reminders and task changes can't reach you while the phone is locked.")
            }
        }
    }
}

private extension AppModel {
    func setting<Value: Sendable>(_ path: WritableKeyPath<AppData, Value> & Sendable) -> Binding<Value> {
        Binding(get: { self.data[keyPath: path] }, set: { new in self.change { $0[keyPath: path] = new } })
    }
}

/// Also opened from the start page.
struct StartTimePage: View {
    @Environment(AppModel.self) private var model

    private var reminds: Binding<Bool> {
        Binding(get: { model.data.morning.reminds }, set: { on in
            model.change { $0.morning.reminds = on }
            if on { Task { await model.askForNotifications() } }
        })
    }

    var body: some View {
        PlainForm {
            Section {
                Toggle("Start time", isOn: reminds.animation(.smooth)).accessibilityIdentifier("startTime")
                if model.data.morning.reminds {
                    DatePicker("Time", selection: model.setting(\.morning.minutes).time(in: model.calendar), displayedComponents: .hourAndMinute)
                    Toggle("Remind me every 2 minutes", isOn: model.setting(\.morning.repeats)).accessibilityIdentifier("repeats")
                    Toggle("Start when I open the app", isOn: model.setting(\.morning.startsOnOpen)).accessibilityIdentifier("startsOnOpen")
                }
            } footer: {
                Text(text)
            }
            NotificationsOff()
            Section {
                NavigationLink("When you get up", destination: WakePage().closesSettings())
                NavigationLink("Open by itself", destination: ShortcutGuide().closesSettings())
            } footer: {
                Text("With Apple's Shortcuts app, Dawnline can tell you that your routine is ready as soon as you're up, or open at a set time.")
            }
        }
        .animation(.smooth, value: model.notificationsBlocked)
        .animation(.smooth, value: model.data.morning)
        .settingsPage("Start time")
    }

    private var text: String {
        let morning = model.data.morning
        guard morning.reminds else { return "A notification tells you when your routine starts, on days that have tasks." }
        var text = "On days that have tasks, a notification tells you it's time. Tap it, and your routine starts."
        if morning.repeats { text += " It comes back every 2 minutes, for up to an hour, until you open Dawnline." }
        if morning.startsOnOpen { text += " Opening the app yourself starts it too, from an hour before until 4 hours after." }
        for profile in model.data.allProfiles { if let minutes = profile.minutes { text += " \(profile.name) has its own start time: \(model.timeText(minutes))." } }
        for routine in model.data.moreRoutines { if let minutes = routine.minutes { text += " \(routine.name) starts at \(model.timeText(minutes))." } }
        return text
    }
}

private struct RoutineSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PlainForm {
            Section {
                CooldownPicker()
                Toggle("Remind me when paused", isOn: model.setting(\.running.remindsWhenPaused)).accessibilityIdentifier("remindsWhenPaused")
            } footer: {
                Text("A cooldown is the break between two tasks. To change a single one, tap its task on the Routine page. While your routine is paused, a notification comes every 5 minutes, for up to 2 hours, until you go on.")
            }
            Section {
                NavigationLink { DayRoutineList().closesSettings() } label: {
                    if model.hasSeveralRoutines { LabeledContent("Routines", value: "\(model.todaysRoutines.count)") } else { Text("Routines") }
                }
                NavigationLink { ProfileList().closesSettings() } label: {
                    // With an empty value VoiceOver would have no name for the row.
                    if model.data.usesProfiles { LabeledContent("Profiles", value: model.todaysProfile.name) } else { Text("Profiles") }
                }
                NavigationLink("Packs", destination: PackList().closesSettings())
                NavigationLink("Ready-made routines", destination: PresetList().closesSettings())
            }
            Section {
                Toggle("Suggest routines", isOn: model.setting(\.suggestsPresets).animation(.smooth)).accessibilityIdentifier("suggestsPresets")
            } footer: {
                Text("Shows ready-made routines on the start screen.")
            }
        }
        .settingsPage("Routine")
    }
}

/// What may show while the app is closed.
private struct LivePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isBlocked = false

    var body: some View {
        PlainForm {
            if isBlocked {
                Section {
                    Button("Turn on Live Activities") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } footer: {
                    Text("They are off for Dawnline, so nothing can show in the Dynamic Island or on the Lock Screen.")
                }
            }
            Section {
                Toggle("Timers", isOn: model.setting(\.live.showsTimers)).accessibilityIdentifier("liveTimers")
            } footer: {
                Text("Your routine, a quick task or the time you track shows at the top of the screen when you leave the app, and on the Lock Screen. Hold it for its buttons. While your iPhone is locked, they work as soon as Face ID has recognized you.")
            }
            Section {
                Toggle("Tasks left today", isOn: model.setting(\.live.showsLeft)).accessibilityIdentifier("liveLeft")
            } footer: {
                Text("How many of today's tasks are still open, while no timer runs.")
            }
        }
        .animation(.smooth, value: isBlocked)
        .task(id: scenePhase) { isBlocked = IslandKeeper.isBlocked }
        .settingsPage("Dynamic Island")
    }
}

private struct ConnectionsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PlainForm {
            Section {
                NavigationLink { CalendarPage().closesSettings() } label: {
                    LabeledContent("Calendar", value: model.eventsBlocked ? "Needs attention" : model.data.events.isOn || model.data.events.addsTasks ? "On" : "Off")
                }
                NavigationLink { RemindersPage().closesSettings() } label: { LabeledContent("Reminders", value: model.remindersBlocked ? "Needs attention" : model.data.reminders.isOn ? "On" : "Off") }
                NavigationLink { ObsidianPage().closesSettings() } label: {
                    LabeledContent("Obsidian", value: model.vaultProblem != nil ? "Needs attention" : model.data.vault?.name ?? "Off")
                }
            } footer: {
                Text("Use Dawnline together with your other apps. Everything here is off until you switch it on.")
            }
        }
        .settingsPage("Connections")
    }
}

private struct AboutPage: View {

    var body: some View {
        PlainForm {
            Section {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
            } footer: {
                Text("No account, no tracking. What you write stays on this iPhone, and in Calendar, Reminders or your Obsidian vault if you connect them. The microphone is only open during a hands-free task and the cooldown right before it, and nothing is recorded.")
            }
        }
        .settingsPage("About")
    }
}

struct ShortcutGuide: View {
    private var steps: [LocalizedStringKey] {
        // Since iOS 27 an automation is a part of a shortcut, and no longer has a page of its own.
        guard #available(iOS 27, *) else {
            return ["Open the Shortcuts app and go to **Automation**.", "Tap **+** and choose **Time of Day**.", "Pick your time, choose **Run Immediately**, then continue.", "Search for **Dawnline** and choose **Start routine**."]
        }
        return ["Open the Shortcuts app and tap **+**.", "Tap **Automation**, then **Time of Day**.", "Tap **Time** and pick yours.", "Search for **Dawnline** and choose **Start routine**."]
    }

    var body: some View {
        PlainForm {
            Section {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in GuideStep(number: index + 1, text: step) }
            } footer: {
                Text("Choose Alarm instead of Time of Day to start with your alarm. If your iPhone is locked at that time, it may not open the app. Keep the start time on as a backup.")
            }
            Section { ShortcutsLink().frame(maxWidth: .infinity) }.listRowBackground(Color.clear)
        }
        .navigationTitle("Open by itself")
        .navigationBarTitleDisplayMode(.inline)
    }
}
