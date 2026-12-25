import ActivityKit
import DawnlineCore
import Foundation

/// Keeps the Dynamic Island and the Lock Screen in line with the app.
@MainActor
final class IslandKeeper {
    /// What they show, or will in a moment. What an earlier launch left there is not known at first.
    private var shown: Island?
    private var isKnown = false
    private var work: Task<Void, Never>?
    /// Someone wiped it off the Lock Screen. It only comes back for something new.
    private var isWiped = false
    private var isThere = false
    /// iOS did not let it start: from the background nothing new can, or it is switched off.
    private var isRefused = false

    /// The app is on the screen again, so what was refused may work now.
    func tryAgain() { if isRefused { (isRefused, isKnown) = (false, false) } }

    func show(_ island: Island?) {
        guard !isKnown || island != shown else { return }
        if island == nil || island?.isTimer != shown?.isTimer { (isWiped, isThere) = (false, false) }
        (shown, isKnown) = (island, true)
        let before = work
        work = Task {
            await before?.value
            // Something newer is on its way.
            guard shown == island, !isWiped else { return }
            switch await Self.put(island, isThere: isThere) {
            case .there: isThere = island != nil
            case .wiped: isWiped = true
            case .refused: isRefused = true
            }
        }
    }

    /// Waits until all of it is where it belongs.
    func settle() async { await work?.value }

    private enum Outcome { case there, wiped, refused }

    /// There is never more than one.
    nonisolated private static func put(_ island: Island?, isThere: Bool) async -> Outcome {
        let live = Activity<IslandActivity>.activities
        guard let island else {
            for old in live { await old.end(nil, dismissalPolicy: .immediate) }
            return .there
        }
        let content = ActivityContent(state: island, staleDate: island.outdated, relevanceScore: island.isTimer ? 100 : 10)
        let going = live.filter { $0.activityState == .active || $0.activityState == .stale }
        if case .finished = island.kind {
            // Off the Dynamic Island at once. The Lock Screen keeps the good news for a moment.
            for old in going { await old.end(content, dismissalPolicy: .after(island.now.end)) }
            return .there
        }
        for old in live where old.id != going.first?.id { await old.end(nil, dismissalPolicy: .immediate) }
        if let first = going.first {
            NSLog("ISLAND update begins, state %@", String(describing: first.activityState))
            await first.update(content)
            NSLog("ISLAND update over")
            return .there
        }
        if isThere { return .wiped }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return .refused }
        do {
            _ = try Activity.request(attributes: IslandActivity(), content: content)
            return .there
        } catch { return .refused }
    }

    /// Switched off for Dawnline in the Settings app.
    static var isBlocked: Bool { !ActivityAuthorizationInfo().areActivitiesEnabled }
}
