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

    @Test func aLongGapIsAShortStep() {
        var scene = CometScene(stage: .dawnCrystal)
        scene.step(1 / 60)
        scene.step(86_400)
        scene.step(-5)
        #expect(scene.marks.count < 400)
        #expect(areSound(scene.marks))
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
