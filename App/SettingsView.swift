import AppIntents
import SwiftUI
import DawnlineCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    private var reminds: Binding<Bool> {
        Binding(get: { model.data.morning.reminds }, set: { on in
            model.change { $0.morning.reminds = on }
            if on { Task { await model.askForNotifications() } }
        })
    }

    private func setting<Value: Sendable>(_ path: WritableKeyPath<AppData, Value> & Sendable) -> Binding<Value> {
        Binding(get: { model.data[keyPath: path] }, set: { new in model.change { $0[keyPath: path] = new } })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Start time", isOn: reminds.animation(.smooth)).accessibilityIdentifier("startTime")
                    if model.data.morning.reminds {
                        DatePicker("Time", selection: setting(\.morning.minutes).time(in: model.calendar), displayedComponents: .hourAndMinute)
                        Toggle("Remind me every 2 minutes", isOn: setting(\.morning.repeats)).accessibilityIdentifier("repeats")
                        Toggle("Start when I open the app", isOn: setting(\.morning.startsOnOpen)).accessibilityIdentifier("startsOnOpen")
                    }
                } footer: {
                    Text(startText)
                }
                if model.notificationsBlocked {
                    Section {
                        Button("Turn on notifications") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        }
                    } footer: {
                        Text("Notifications are off for Dawnline, so reminders and task changes can't reach you while the phone is locked.")
                    }
                }
                Section {
                    CooldownPicker()
                    Toggle("Remind me when paused", isOn: setting(\.running.remindsWhenPaused)).accessibilityIdentifier("remindsWhenPaused")
                } header: {
                    Text("During your routine")
                } footer: {
                    Text("The cooldown is the break between two tasks. While your routine is paused, a notification comes every 5 minutes, for up to 2 hours, until you go on.")
                }
                Section {
                    NavigationLink("Open by itself", destination: ShortcutGuide())
                } footer: {
                    Text("Use Apple's Shortcuts app to open Dawnline at a set time.")
                }
                Section("Customization") {
                    NavigationLink { AppIconPage() } label: { LabeledContent("App icon") { Text(AppIcon.current.title) } }
                }
                Section {
                    NavigationLink { ProfileList() } label: {
                        // With an empty value VoiceOver would have no name for the row.
                        if model.data.usesProfiles { LabeledContent("Profiles", value: model.todaysProfile.name) } else { Text("Profiles") }
                    }
                    NavigationLink("Ready-made routines", destination: PresetList())
                    NavigationLink("Packs", destination: PackList())
                    Toggle("Suggest routines", isOn: Binding(get: { model.data.suggestsPresets }, set: { on in withAnimation(.smooth) { model.change { $0.suggestsPresets = on } } }))
                        .accessibilityIdentifier("suggestsPresets")
                } header: {
                    Text("Routine")
                } footer: {
                    Text("Shows ready-made routines on the start screen.")
                }
                Section("Connections") {
                    NavigationLink { CalendarPage() } label: {
                        LabeledContent("Calendar", value: model.eventsBlocked ? "Needs attention" : model.data.events.isOn || model.data.events.addsTasks ? "On" : "Off")
                    }
                    NavigationLink { RemindersPage() } label: { LabeledContent("Reminders", value: model.data.reminders.isOn ? "On" : "Off") }
                    NavigationLink { ObsidianPage() } label: {
                        LabeledContent("Obsidian", value: model.vaultProblem != nil ? "Needs attention" : model.data.vault?.name ?? "Off")
                    }
                }
                Section("To-do") {
                    NavigationLink { BinPage() } label: { LabeledContent("Bin", value: "\(model.data.bin.count)") }
                }
                Section("About") {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                    Text("No account, no tracking. What you write stays on this iPhone, and in Calendar, Reminders or your Obsidian vault if you connect them.").foregroundStyle(Palette.soft)
                }
            }
            .animation(.smooth, value: model.notificationsBlocked)
            .animation(.smooth, value: model.data.morning)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { DoneButton() } }
        }
    }
}

extension SettingsView {
    private var startText: String {
        let morning = model.data.morning
        guard morning.reminds else { return "A notification tells you when your routine starts, on days that have tasks." }
        var text = "On days that have tasks, a notification tells you it's time. Tap it, and your routine starts."
        if morning.repeats { text += " It comes back every 2 minutes, for up to an hour, until you open Dawnline." }
        if morning.startsOnOpen { text += " Opening the app yourself starts it too, from an hour before until 4 hours after." }
        return text
    }
}

struct ShortcutGuide: View {
    private let steps: [LocalizedStringKey] = [
        "Open the Shortcuts app and go to **Automation**.",
        "Tap **+** and choose **Time of Day**.",
        "Pick your time, choose **Run Immediately**, then continue.",
        "Search for **Dawnline** and choose **Start routine**."
    ]

    var body: some View {
        Form {
            Section {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(spacing: 14) {
                        Text("\(index + 1)")
                            .font(.headline)
                            .foregroundStyle(Palette.toneInk)
                            .frame(width: 36, height: 36)
                            .background { ScallopShape(amount: 1).fill(Palette.tone) }
                        Text(step)
                    }
                    .accessibilityElement(children: .combine)
                }
            } footer: {
                Text("If your iPhone is locked at that time, it may not open the app. Keep the start time on as a backup.")
            }
            Section { ShortcutsLink().frame(maxWidth: .infinity) }.listRowBackground(Color.clear)
        }
        .navigationTitle("Open by itself")
        .navigationBarTitleDisplayMode(.inline)
    }
}
