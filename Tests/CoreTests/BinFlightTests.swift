@testable import DawnlineCore
import Foundation
import Testing

@Suite struct BinFlightTests {
    /// The first row of the to-do page and the bin beside the tab bar, on an iPhone that is 402 points wide.
    private let flight = BinFlight(row: Spot(201, 240), width: 370, height: 70, bin: Spot(338, 804))

    @Test func itStartsAsTheRow() {
        #expect(flight.pose(at: 0) == BinFlight.Pose(x: 201, y: 240, width: 370, height: 70, title: 1, scale: 1, angle: 0, opacity: 1))
        #expect(flight.pose(at: -1) == flight.pose(at: 0))
    }

    @Test func itEndsInTheBin() {
        let end = flight.pose(at: BinFlight.length)
        #expect(end.x == 338 && end.y == 806 && end.opacity == 0)
        #expect(flight.pose(at: 9) == end)
    }

    /// Once it was gone from the screen without any test noticing.
    @Test func itCanBeSeenAllTheWay() {
        for time in stride(from: 0, through: 0.84, by: 0.01) {
            let pose = flight.pose(at: time)
            #expect(pose.opacity == 1, "at \(time)")
            #expect((20...382).contains(pose.x) && (60...806).contains(pose.y), "at \(time): \(pose.x), \(pose.y)")
            #expect(pose.width * pose.scale > 15 && pose.height * pose.scale > 15, "at \(time)")
        }
    }

    @Test func itNeverJumps() {
        var last = flight.pose(at: 0), highest = last.y
        for picture in 1...112 {
            let pose = flight.pose(at: Double(picture) / 120)
            let way = ((pose.x - last.x) * (pose.x - last.x) + (pose.y - last.y) * (pose.y - last.y)).squareRoot()
            #expect(way < 24, "\(way) points from one picture to the next")
            #expect(abs(pose.angle - last.angle) < 2 && abs(pose.scale - last.scale) < 0.03)
            highest = min(highest, pose.y)
            last = pose
        }
        #expect(highest < 212, "it swings up before it falls")
    }

    /// From a row right above the bin it still has to come from above.
    @Test func itFallsInFromAbove() {
        let low = BinFlight(row: Spot(201, 700), width: 370, height: 70, bin: Spot(338, 804))
        #expect(stride(from: 0, to: BinFlight.length, by: 0.01).map { low.pose(at: $0).y }.min()! < 660)
        #expect(low.pose(at: BinFlight.lid).y < 804 - 60, "the lid is open before it gets there")
    }
}
