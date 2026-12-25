import ActivityKit
import Foundation

enum IslandTrial {
    @MainActor static func start() {
        guard ProcessInfo.processInfo.arguments.contains("-island") else { return }
        let now = Date.now
        func step(_ name: String, _ symbol: String, _ from: Double, _ to: Double) -> RunActivity.Step { .init(name: name, symbol: symbol, start: now.addingTimeInterval(from), end: now.addingTimeInterval(to)) }
        let steps = [step("Shower", "shower.fill", 0, 40), step("Get dressed", "tshirt.fill", 55, 115), step("Breakfast", "fork.knife", 125, 185)]
        do {
            let live = try Activity.request(attributes: RunActivity(), content: .init(state: .init(steps: steps, done: 1), staleDate: now.addingTimeInterval(40)))
            print("ISLAND started", live.id, ActivityAuthorizationInfo().areActivitiesEnabled)
        } catch { print("ISLAND failed", error) }
    }
}
