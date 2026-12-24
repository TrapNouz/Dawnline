import Foundation
import Testing
@testable import DawnlineCore

private extension Mark {
    /// Every number in it.
    var numbers: [Double] {
        switch self {
        case .light(_, let at, let radius, let opacity, _), .disc(_, let at, let radius, let opacity): [at.x, at.y, radius, opacity]
        case .shape(let corners, _, let opacity, let edge, let width): corners.flatMap { [$0.x, $0.y] } + [opacity, edge, width]
        case .star(_, let at, let radius, let turn, let bend, let opacity): [at.x, at.y, radius, turn, bend, opacity]
        case .line(_, let from, let to, let width, let opacity): [from.x, from.y, to.x, to.y, width, opacity]
        case .ring(_, let at, let across, let up, let width, let opacity): [at.x, at.y, across, up, width, opacity]
        case .ray(let at, let angle, let length, let width, let opacity): [at.x, at.y, angle, length, width, opacity]
        }
    }
}

private func areSound(_ marks: [Mark]) -> Bool {
    for mark in marks { for number in mark.numbers where !number.isFinite { return false } }
    return true
}

@Suite struct CometSceneTests {
    @Test(arguments: Stage.allCases) func everyStageFliesAndStaysInItsSky(stage: Stage) {
        var scene = CometScene(stage: stage), most = 0
        for _ in 0..<600 {
            scene.step(1 / 60)
            most = max(most, scene.marks.count)
        }
        #expect(areSound(scene.marks))
        // It has arrived: its light is somewhere in the middle of the sky.
        #expect(CometScene.body(stage, at: Spot(195, 185), size: 1, time: 3).count > 3)
        #expect(most < 1500, "\(most) shapes are too many to paint 60 times a second")
    }

    /// The trail must not get longer or shorter with the speed of the screen, or after a hiccup.
    @Test func itLooksTheSameOnFastScreens() {
        var slow = CometScene(stage: .comet), fast = CometScene(stage: .comet)
        for _ in 0..<180 { slow.step(1 / 60) }
        for _ in 0..<360 { fast.step(1 / 120) }
        #expect(abs(Double(slow.marks.count) / Double(fast.marks.count) - 1) < 0.12)
    }

    /// On a phone that is busy, the trail must not fall apart into separate dots.
    @Test(arguments: [Stage.meteor, .comet, .brightComet, .starShard]) func theTrailHasNoGapsWhenPicturesAreDropped(stage: Stage) {
        var scene = CometScene(stage: stage)
        for _ in 0..<100 { scene.step(1 / 22) }
        // Smaller ones are sparks, and this colour is the glow on the meteor itself.
        let puffs = scene.marks.compactMap { mark -> Spot? in if case .light(let colour, let at, let radius, _, true) = mark, radius < 35, radius > 7, colour != RGB(0xFFB070) { at } else { nil } }
        #expect(puffs.count > 60)
        var gap = 0.0
        for puff in puffs {
            let nearest = puffs.filter { $0 != puff }.map { hypot($0.x - puff.x, $0.y - puff.y) }.min() ?? 0
            gap = max(gap, nearest)
        }
        #expect(gap < 6, "\(gap) between two of them")
    }

    /// With Reduce Motion nothing moves, but it is still a comet and not a ball.
    @Test func theStillPictureHasATrail() {
        #expect(CometScene.still(.comet).count > CometScene.body(.comet, at: Spot(0, 0), size: 1, time: 0).count + 300)
        #expect(CometScene.still(.comet) == CometScene.still(.comet))
    }

    @Test func aLongGapIsAShortStep() {
        var scene = CometScene(stage: .dawnCrystal)
        scene.step(1 / 60)
        scene.step(86_400)
        scene.step(-5)
        #expect(scene.marks.count < 400)
        #expect(areSound(scene.marks))
    }
}

@Suite struct CrystalTests {
    /// They must not cover each other, whatever has grown.
    @Test func sunsStayClearOfTheSmallCrystals() {
        let small = Crystal().around(Spot(195, 185), 12, time: 0)
        func corners(_ marks: [Mark]) -> [Spot] { marks.flatMap { mark -> [Spot] in if case .shape(let corners, _, _, _, _) = mark { corners } else { [] } } }
        let stars = CometScene.finished(8, time: 1).compactMap { mark -> Spot? in if case .star(_, let at, _, _, _, _) = mark { at } else { nil } }
        #expect(stars.count == 8)
        for star in stars { for corner in corners(small) { #expect(hypot(star.x - corner.x, star.y - corner.y) > 17) } }
    }

    @Test func theColoursComeRoundAgain() {
        #expect(Crystal(0).glow != Crystal(1).glow)
        #expect(Crystal(Crystal.count).glow == Crystal(0).glow)
        #expect(Set((0..<Crystal.count).map { Crystal($0).highlight }).count == Crystal.count)
    }

    @Test func aCrystalThatWasChosenStays() {
        var journey = Journey(xp: Journey.xp(toReach: 50) + Journey.xpForRay * 24)
        #expect(journey.suns == 2 && journey.flying == Crystal(2))
        journey.chosenCrystal = 1
        #expect(journey.flying == Crystal(1) && journey.newest == Crystal(2))
        journey.chosenCrystal = 9
        #expect(journey.flying == Crystal(2), "one that is not there yet")
    }

    @Test func theWayToTheNextSmallCrystal() {
        let journey = Journey(xp: Journey.xp(toReach: 50) + 475)
        #expect(journey.rayFraction == 0.25 && journey.xpToRay == 1425 && journey.rays == 0)
    }
}

@Suite struct DawnMomentTests {
    /// The smallest iPhone, and the usual one: how high they are when they are drawn 390 wide.
    @Test(arguments: [694.0, 848.0]) func itEndsWithTheButtonOnEveryPhone(height: Double) {
        var moment = DawnMoment(height: height), time = 0.0, most = 0
        #expect(moment.words == 0 && moment.button == 0)
        while moment.button < 1, time < 20 {
            moment.step(1 / 60)
            time += 1 / 60
            let marks = moment.behind + moment.front
            most = max(most, marks.count)
            #expect(areSound(marks))
        }
        #expect((4.5...6.5).contains(time), "\(time) seconds")
        #expect(moment.words == 1)
        #expect(most < 2000, "\(most) shapes are too many")
    }

    @Test func withReduceMotionItIsOverAtOnce() {
        let moment = DawnMoment(height: 848, isOver: true)
        #expect(moment.words == 1 && moment.button == 1)
        #expect(areSound(moment.behind + moment.front) && moment.behind.count > 50)
    }
}

@Suite struct CometJumpTests {
    @Test(arguments: Stage.allCases) func itLandsOnTheNewTabAndComesToRest(stage: Stage) {
        for (from, to) in [(0, 1), (1, 0), (0, 2), (2, 0), (1, 2)] {
            var jump = CometJump(stage: stage, tab: from), time = 0.0
            #expect(!jump.isMoving)
            jump.jump(to: to)
            while jump.isMoving, time < 5 {
                jump.step(1 / 60)
                time += 1 / 60
                #expect(areSound(jump.front + jump.behind))
            }
            #expect(time < 2.2, "\(time) seconds")
            #expect(jump.hasArrived && jump.tab == to)
            #expect(jump.highlight.x == jump.places.tabs[to])
            #expect(jump.highlight.width == jump.places.tabWidth && jump.highlight.opacity == 1)
            #expect((0..<3).map { jump.lift(of: $0) } == [0, 0, 0] && jump.barLift == 0 && jump.plusLift == 0)
        }
    }

    @Test func itsTrailIsTheSameOnFastScreens() {
        var slow = CometJump(stage: .crystal, tab: 0), fast = CometJump(stage: .crystal, tab: 0)
        slow.jump(to: 1)
        fast.jump(to: 1)
        for _ in 0..<24 { slow.step(1 / 60) }
        for _ in 0..<48 { fast.step(1 / 120) }
        func lights(_ jump: CometJump) -> Double { Double(jump.front.filter { if case .light = $0 { true } else { false } }.count) }
        #expect(abs(lights(slow) / lights(fast) - 1) < 0.1, "\(lights(slow)) and \(lights(fast))")
    }

    /// A quick second tap while the comet is still in the air.
    @Test func anotherTapInTheAirGoesToThatTab() {
        var jump = CometJump(stage: .crystal, tab: 0)
        jump.jump(to: 1)
        for _ in 0..<15 { jump.step(1 / 60) }
        jump.jump(to: 2)
        for _ in 0..<150 { jump.step(1 / 60) }
        #expect(!jump.isMoving && jump.tab == 2)
        #expect(jump.highlight.x == jump.places.tabs[2])
    }

    /// Someone further along must be able to show it.
    @Test func everyStageIsStrongerThanTheOneBefore() {
        let powers = Stage.allCases.map { CometJump.Power.of($0) }
        for (before, after) in zip(powers, powers.dropFirst()) {
            #expect(after.size > before.size && after.hop > before.hop && after.trail > before.trail && after.glow > before.glow)
        }
        // Except for the sparks of the last one: it is calm, and has the dawn instead.
        for (before, after) in zip(powers.dropLast(), powers.dropFirst().dropLast()) { #expect(after.launch > before.launch && after.landing > before.landing) }
        #expect(powers[6].landing < powers[5].landing)
    }

    @Test func aNewStageLandsOnceMore() {
        var jump = CometJump(stage: .comet, tab: 1), time = 0.0
        jump.celebrate()
        #expect(jump.isMoving && jump.hasArrived)
        jump.step(1 / 60)
        #expect(!jump.front.isEmpty)
        while jump.isMoving, time < 5 {
            jump.step(1 / 60)
            time += 1 / 60
        }
        #expect(time < 2 && jump.tab == 1)
    }

    @Test func onlyTheHigherStagesShine() {
        for stage in Stage.allCases {
            var jump = CometJump(stage: stage, tab: 1)
            jump.shine()
            #expect(jump.isMoving == (stage >= .brightComet))
        }
    }

    @Test func onlyTheLastStageBringsTheDawn() {
        for stage in Stage.allCases {
            var jump = CometJump(stage: stage, tab: 0), hadDawn = false
            jump.jump(to: 1)
            for _ in 0..<60 {
                jump.step(1 / 60)
                if !jump.bands.isEmpty { hadDawn = true }
            }
            #expect(hadDawn == (stage == .dawnCrystal))
        }
    }
}
