import AppIntents

/// Lets a Shortcuts automation open Dawnline and start the routine at a set time.
struct StartRoutineIntent: AppIntent {
    static let title: LocalizedStringResource = "Start routine"
    static let description = IntentDescription("Opens Dawnline and starts the routine that fits the time.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.startRoutineForNow()
        return .result()
    }
}

struct DawnlineShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartRoutineIntent(),
                    phrases: ["Start my routine in \(.applicationName)", "Start \(.applicationName)"],
                    shortTitle: "Start routine", systemImageName: "sun.horizon.fill")
        AppShortcut(intent: GotUpIntent(), phrases: ["I'm up in \(.applicationName)", "Tell \(.applicationName) I'm up"], shortTitle: "I'm up", systemImageName: "sunrise.fill")
    }
}
