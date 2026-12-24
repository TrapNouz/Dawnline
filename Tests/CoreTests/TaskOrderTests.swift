import Foundation
import Testing
@testable import DawnlineCore

@Suite struct TaskOrderTests {
    private let heights = [60.0, 60, 100, 60]
    private func sliding(_ from: Int, _ moved: Double, gap: Double = 0) -> Sliding { Sliding(from: from, moved: moved, heights: heights, gap: gap) }

    @Test func itChangesPlaceOncePastTheMiddleOfTheNextRow() {
        #expect(sliding(0, 29).target == 0)
        #expect(sliding(0, 31).target == 1)
        // The third row is higher, so its middle comes later.
        #expect(sliding(0, 109).target == 1)
        #expect(sliding(0, 111).target == 2)
        #expect(sliding(3, -49).target == 3)
        #expect(sliding(3, -51).target == 2)
        #expect(sliding(1, 0).target == 1)
    }

    @Test func itStopsAtTheEnds() {
        #expect(sliding(3, -5000).target == 0)
        #expect(sliding(3, -5000).moved == -232)
        #expect(sliding(0, 5000).target == 3)
        #expect(sliding(0, 5000).moved == 232)
        #expect(Sliding(from: 0, moved: 90, heights: [60], gap: 3).target == 0)
    }

    @Test func theOthersMakeRoom() {
        let down = sliding(0, 170, gap: 6)
        #expect(down.target == 2)
        #expect((0..<4).map { down.place(of: $0) } == [2, 0, 1, 3])
        #expect((0..<4).map { down.offset(of: $0) } == [170, -66, -66, 0])
        let up = sliding(2, -140)
        #expect((0..<4).map { up.place(of: $0) } == [1, 2, 0, 3])
        #expect((0..<4).map { up.offset(of: $0) } == [100, 100, -132, 0])
    }

    /// When it is let go, nothing but the row itself may move: the new places are where the rows already are.
    @Test func theNewOrderFitsWhatIsOnTheScreen() {
        for from in heights.indices {
            for moved in stride(from: -240.0, through: 240, by: 7) {
                let now = sliding(from, moved, gap: 6), order = now.order(of: Array(heights.indices))
                for index in heights.indices where index != from {
                    let before = heights[..<index].reduce(0) { $0 + $1 + 6 } + now.offset(of: index)
                    let place = order.firstIndex(of: index)!
                    #expect(place == now.place(of: index))
                    #expect(before == order[..<place].reduce(0) { $0 + heights[$1] + 6 })
                }
                #expect(order[now.target] == from)
            }
        }
    }

    @Test func tasksOfOtherDaysKeepTheirPlace() {
        let work = RoutineProfile(name: "Work")
        var other = RoutineTask(name: "Emails", symbol: "envelope", minutes: 5)
        other.profileID = work.id
        let names = ["Shower", "Gym", "Breakfast", "Read"]
        let tasks = names.map { RoutineTask(name: $0, symbol: "star", minutes: 5, weekdays: $0 == "Gym" ? [2] : RoutineTask.everyDay) }
        var data = AppData(tasks: [tasks[0], other, tasks[1], tasks[2], tasks[3]])
        data.profiles = [work]
        data.setOrder([tasks[3], tasks[0], tasks[2]].map(\.id), in: RoutineProfile.mainID)
        #expect(data.tasks.map(\.name) == ["Read", "Emails", "Gym", "Shower", "Breakfast"])
        #expect(Set(data.tasks.map(\.id)).count == 5, "none is lost or there twice")
    }

    @Test func theWayToEditIsRemembered() throws {
        var data = AppData()
        #expect(data.editStyle == .cards)
        data.editStyle = .page
        let saved = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: saved).editStyle == .page)
        // A way that a later version has, and data from before there was a choice.
        var old = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        old["editStyle"] = "hologram"
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old)).editStyle == .cards)
        old["editStyle"] = nil
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old)).editStyle == .cards)
    }
}
