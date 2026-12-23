import AppIntents
import SwiftUI
import DawnlineCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var reminds: Binding<Bool> {
        Binding(get: { model.data.morning.reminds }, set: { on in
            model.change { $0.morning.reminds = on }
            if on { Task { await model.askForNotifications() } }
        })
    }

    private var time: Binding<Date> {
        Binding(get: {
            let minutes = model.data.morning.minutes
            return model.calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        }, set: { date in
            let parts = model.calendar.dateComponents([.hour, .minute], from: date)
            model.change { $0.morning.minutes = (parts.hour ?? 7) * 60 + (parts.minute ?? 0) }
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Morning reminder", isOn: reminds)
                    if model.data.morning.reminds { DatePicker("Time", selection: time, displayedComponents: .hourAndMinute) }
                } footer: {
                    Text("Comes on days that have tasks. Tap it to start your routine.")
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
                    NavigationLink("Open by itself", destination: ShortcutGuide())
                } footer: {
                    Text("Use Apple's Shortcuts app to open Dawnline at a set time.")
                }
                Section("About") {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                    Text("Everything stays on this iPhone. No account, no tracking.").foregroundStyle(Palette.soft)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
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
                Text("If your iPhone is locked at that time, it may not open the app. Keep the morning reminder on as a backup.")
            }
            Section { ShortcutsLink().frame(maxWidth: .infinity) }.listRowBackground(Color.clear)
        }
        .navigationTitle("Open by itself")
        .navigationBarTitleDisplayMode(.inline)
    }
}
