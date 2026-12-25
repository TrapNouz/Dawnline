import AppIntents
import CoreMotion
import DawnlineCore

/// What Shortcuts shows when an automation could not do its part.
enum WakeError: Error, CustomLocalizedStringResourceConvertible {
    case locked, notificationsOff, noSteps, stepsOff

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .locked: "Unlock your iPhone once after turning it on. Before that, Dawnline can't read your routine."
        case .notificationsOff: "Notifications are off for Dawnline. Turn them on in the Settings app, so that it can reach you."
        case .noSteps: "This device can't count steps."
        case .stepsOff: "Dawnline can't see your steps. Turn on Motion & Fitness for it in the Settings app."
        }
    }
}

/// For an automation that runs when an alarm is off, when someone wakes up or when the iPhone leaves its charger.
struct GotUpIntent: AppIntent {
    static let title: LocalizedStringResource = "I'm up"
    static let description = IntentDescription("Sends you a notification that your routine is ready. For an automation that runs when you get up.")
    static let supportedModes: IntentModes = .background

    @MainActor
    func perform() async throws -> some IntentResult {
        NSLog("WAKE up in")
        try await AppModel.shared.gotUp()
        NSLog("WAKE up out")
        return .result()
    }
}

/// For an automation that runs a little before someone gets up. It waits in the background until they walk.
/// Only since iOS 27 an action may go on for longer than half a minute.
@available(iOS 27, *)
struct FirstStepsIntent: LongRunningIntent {
    static let title: LocalizedStringResource = "Wait for my first steps"
    static let description = IntentDescription("Sends you a notification that your routine is ready as soon as you walk with your iPhone. For an automation that runs a little before you get up.")
    static let supportedModes: IntentModes = .background

    /// Shortcuts reads these numbers without running the app, so they have to be written out. They are the ones in `FirstSteps`.
    @Parameter(title: "Hours", default: 3, inclusiveRange: (1, 8))
    var hours: Int

    static var parameterSummary: some ParameterSummary { Summary("Wait for my first steps, for up to \(\.$hours) hours") }

    func perform() async throws -> some IntentResult {
        NSLog("WAKE steps in")
        try await AppModel.shared.checkWakeUp()
        NSLog("WAKE steps checked")
        guard await Pedometer.isThere else { throw WakeError.noSteps }
        guard await !Pedometer.isBlocked else { throw WakeError.stepsOff }
        let wait = FirstSteps(start: .now, hours: hours)
        try await performBackgroundTask { try await look(for: wait) }
        return .result()
    }

    /// Looks every few seconds, and tells iOS each time that it goes on.
    private func look(for wait: FirstSteps) async throws {
        NSLog("WAKE steps inside")
        progress.totalUnitCount = Int64(wait.end.timeIntervalSince(wait.start))
        progress.localizedDescription = String(localized: "Waiting for your first steps")
        progress.localizedAdditionalDescription = String(localized: "Until \(wait.end.formatted(date: .omitted, time: .shortened))")
        // It also ends when the routine was started without a word.
        while await AppModel.shared.waitsForSteps, !wait.isOver(at: .now) {
            if FirstSteps.isWalking(steps: try await Pedometer.steps(since: wait.start)) { return try await AppModel.shared.gotUp() }
            NSLog("WAKE steps wait %d", Int(Date.now.timeIntervalSince(wait.start)))
            progress.completedUnitCount = Int64(wait.part(at: .now) * Double(progress.totalUnitCount))
            try await Task.sleep(for: .seconds(FirstSteps.pause))
        }
    }
}

// Only for finding out what iOS allows. Not part of the app.
struct ProbePlain: AppIntent {
    static let title: LocalizedStringResource = "Probe plain"
    static let supportedModes: IntentModes = .background
    func perform() async throws -> some IntentResult {
        NSLog("WAKE plain in")
        return .result()
    }
}

struct ProbeMain: AppIntent {
    static let title: LocalizedStringResource = "Probe main"
    static let supportedModes: IntentModes = .background
    @MainActor
    func perform() async throws -> some IntentResult {
        NSLog("WAKE main in")
        try await AppModel.shared.checkWakeUp()
        NSLog("WAKE main checked")
        return .result()
    }
}

struct ProbeSlow: AppIntent {
    static let title: LocalizedStringResource = "Probe slow"
    static let supportedModes: IntentModes = .background
    func perform() async throws -> some IntentResult {
        for second in 0..<45 {
            NSLog("WAKE slow %d", second)
            try await Task.sleep(for: .seconds(1))
        }
        return .result()
    }
}

/// Apple's own example, with a wait in place of the upload.
@available(iOS 27, *)
struct ProbeLong: LongRunningIntent {
    static let title: LocalizedStringResource = "Probe long"
    static let supportedModes: IntentModes = .background
    func perform() async throws -> some IntentResult {
        NSLog("WAKE long in")
        try await performBackgroundTask {
            NSLog("WAKE long inside")
            progress.totalUnitCount = 100
            progress.localizedDescription = "Uploading file"
            for chunk in 0..<50 {
                try Task.checkCancellation()
                NSLog("WAKE long %d", chunk)
                try await Task.sleep(for: .seconds(1))
                progress.completedUnitCount = Int64(chunk * 2 + 2)
                progress.localizedAdditionalDescription = "\(chunk * 2 + 2)% complete"
            }
        }
        NSLog("WAKE long out")
        return .result()
    }
}

/// The steps the iPhone counts by itself, also while the app sleeps.
@MainActor
enum Pedometer {
    #if targetEnvironment(simulator)
    // A simulator has no feet. There, someone gets up after a minute and a half.
    static let isThere = true, isBlocked = false
    static var isAllowed = false
    static func ask() async { isAllowed = true }
    static func steps(since start: Date) async throws -> Int { Date.now.timeIntervalSince(start) < 90 ? 0 : 20 }
    #else
    private static let counter = CMPedometer()

    static var isThere: Bool { CMPedometer.isStepCountingAvailable() }
    static var isAllowed: Bool { CMPedometer.authorizationStatus() == .authorized }
    static var isBlocked: Bool { CMPedometer.authorizationStatus() == .denied || CMPedometer.authorizationStatus() == .restricted }

    /// iOS asks for permission the first time an app wants to know about steps.
    static func ask() async { _ = try? await steps(since: .now.addingTimeInterval(-60)) }

    static func steps(since start: Date) async throws -> Int {
        try await withCheckedThrowingContinuation { answer in
            // Comes on a thread of its own.
            counter.queryPedometerData(from: start, to: .now) { @Sendable data, error in
                if let data { answer.resume(returning: data.numberOfSteps.intValue) } else { answer.resume(throwing: error ?? WakeError.stepsOff) }
            }
        }
    }
    #endif
}
