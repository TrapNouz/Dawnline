import Foundation
import Testing
@testable import DawnlineCore

@Suite struct CornerTests {
    private func all(_ c: Corners) -> [Double] { [c.topLeading, c.topTrailing, c.bottomTrailing, c.bottomLeading] }

    @Test(arguments: CornerStyle.allCases) func rowsOfAGroupFitTogether(style: CornerStyle) {
        for isInside in [false, true] {
            let first = style.card(0, of: 3, isInside: isInside), middle = style.card(1, of: 3, isInside: isInside), last = style.card(2, of: 3, isInside: isInside)
            let alone = style.card(isInside: isInside)
            #expect([first.topLeading, first.topTrailing] == [alone.topLeading, alone.topTrailing], "the group starts like a card")
            #expect([last.bottomTrailing, last.bottomLeading] == [alone.bottomTrailing, alone.bottomLeading], "and ends like one")
            if style.joinsRows {
                #expect(style.gap == 0)
                #expect(all(middle) == [0, 0, 0, 0], "nothing shows between rows on one card")
                #expect(first.bottomLeading == 0 && last.topLeading == 0)
            } else {
                #expect(style.gap > 0)
                #expect(all(middle).allSatisfy { $0 > 0 }, "a card of its own has corners")
            }
        }
        #expect(style.card(isInside: true).average < style.card().average, "a card on a card has smaller corners")
    }

    @Test(arguments: CornerStyle.allCases) func buttonsGiveWhenPressed(style: CornerStyle) {
        for height in [28.0, 48, 64] {
            let resting = style.button(height: height), pressed = style.button(height: height, isPressed: true)
            #expect(resting != pressed)
            #expect((all(resting) + all(pressed)).allSatisfy { $0 >= 0 && $0 <= height / 2 }, "corners never cross")
        }
        #expect(all(style.square(56)).allSatisfy { $0 > 0 && $0 <= 28 })
    }

    @Test func everyStyleLooksDifferent() {
        #expect(Set(CornerStyle.allCases.map { "\($0.card(0, of: 2)) \($0.card(1, of: 2)) \($0.gap)" }).count == CornerStyle.allCases.count)
        #expect(Set(CornerStyle.allCases.map { "\($0.button(height: 60))" }).count >= 5)
    }

    @Test func cornersShrinkToFit() {
        let round = Corners(all: 30, bend: .round)
        #expect(round.fitted(width: 300, height: 62) == round)
        #expect(round.fitted(width: 300, height: 40).topLeading == 20, "a pill at most")
        #expect(round.fitted(width: 30, height: 300).topLeading == 15)
        #expect(round.fitted(width: 300, height: 100, inset: 2).topLeading == 28, "a line inside runs along the edge")
        #expect(round.fitted(width: 300, height: 100, inset: 50).average == 0)
        #expect(round.fitted(width: 0, height: 0).average == 0)
        let leaf = CornerStyle.leaf.card().fitted(width: 300, height: 22)
        #expect(abs(leaf.topLeading + leaf.bottomLeading - 22) < 0.001 && leaf.topLeading > leaf.bottomLeading, "its form stays")
        #expect(CornerStyle.crisp.card(1, of: 3).fitted(width: 300, height: 50).average == 0)
    }

    /// iOS only rounds the shape a page grows out of evenly. It lies behind the card, and must not look out at a corner.
    @Test(arguments: CornerStyle.allCases) func theShapeBehindACardStaysHidden(style: CornerStyle) {
        for corners in [style.card(), style.card(isInside: true), style.square(62)] {
            let radius = corners.radiusBehind
            for reach in [corners.topLeading, corners.topTrailing, corners.bottomTrailing, corners.bottomLeading] {
                // How far both stay away from the tip of the corner, on the line to the middle.
                let card = corners.bend == .cut ? reach / 2.0.squareRoot() : reach * (2.0.squareRoot() - 1)
                #expect(radius * (2.0.squareRoot() - 1) >= card - 0.001)
            }
        }
    }

    /// The frame around an open folder runs along its cards, equally far from them on every side.
    @Test(arguments: CornerStyle.allCases) func aFrameFollowsTheCardInside(style: CornerStyle) {
        let card = style.card(), frame = card.around(7)
        #expect(frame.bend == card.bend)
        for (inner, outer) in [(card.topLeading, frame.topLeading), (card.topTrailing, frame.topTrailing)] {
            // Along the line from the tip of the corner to the middle, seen from the tip of the frame.
            let share = card.bend == .cut ? 1 / 2.0.squareRoot() : 2.0.squareRoot() - 1
            let gap = 7 * 2.0.squareRoot() + inner * share - outer * share
            #expect(abs(gap - 7) < 0.02, "\(gap) points at the corner")
        }
    }

    @Test func theChoiceIsSaved() throws {
        var data = AppData()
        #expect(data.corners == .smooth, "Apple's look comes first")
        data.corners = .leaf
        let bytes = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: bytes).corners == .leaf)
        // From before there was a choice, and from a later version with a style this one does not know.
        var json = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        json["corners"] = "somethingNew"
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: json)).corners == .smooth)
        json["corners"] = nil
        #expect(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: json)).corners == .smooth)
    }
}
