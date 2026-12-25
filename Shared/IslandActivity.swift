import ActivityKit
import AppIntents
import DawnlineCore
import Foundation

/// What iOS shows in the Dynamic Island and on the Lock Screen. `Widgets` draws it.
struct IslandActivity: ActivityAttributes {
    typealias ContentState = Island
}

/// A button in the Dynamic Island or on the Lock Screen. iOS runs it inside of the app, without opening it.
struct IslandPress: LiveActivityIntent {
    static let title: LocalizedStringResource = "Press a button of Dawnline"
    /// It makes no sense in the Shortcuts app.
    static let isDiscoverable = false

    @Parameter(title: "Button")
    var button: String
    @Parameter(title: "Task")
    var subject: String?

    init() {}
    init(_ button: IslandButton, on subject: UUID? = nil) {
        self.button = button.rawValue
        self.subject = subject?.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        NSLog("ISLAND perform %@", button)
        if let button = IslandButton(rawValue: button) { await Self.handle?(button, subject.flatMap { UUID(uuidString: $0) }) }
        return .result()
    }

    /// Set by the app. The part that draws the buttons has nothing to do with what they change.
    @MainActor static var handle: ((IslandButton, UUID?) async -> Void)?
}
