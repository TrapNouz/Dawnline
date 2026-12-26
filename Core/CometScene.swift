import Foundation

/// The comet in the sky of Journey. Every stage flies in its own way, with its own trail.
/// Drawn on a sky 390 wide and 400 high, whatever the size of the screen.
public struct CometScene: Sendable {
    public static let width = 390.0, height = 400.0

    public let stage: Stage
    /// For the last stage: which crystal it is, how far it has grown, and how many are finished.
    public let crystal: Crystal, rays: Int, suns: Int
    /// By day there are no stars.
    public var isDay = false
    private var time = 0.0
    private var dice: Dice
    private var stars: [Star]
    private var bits: [Bit] = []
    private var trails: [[Puff]] = [[], [], []]
    private var last: Spot?
    /// Where a shard darts from and to, and when.
    private var dart = (from: Spot(0, 0), to: Spot(0, 0), start: 0.0, next: 0.0)
    private var due: [Bit.Kind: Double] = [:]
    /// The part of a puff that the last picture had no time for.
    private var owed = 0.0

    private struct Star: Sendable { var x: Double, y: Double; let size: Double, light: Double, depth: Double, phase: Double }
    private struct Puff: Sendable { var x: Double, y: Double, age = 0.0, front = true }
    private struct Bit: Sendable {
        enum Kind: Sendable { case ember, smoke, star, shard, mote, ring }
        let kind: Kind
        var x: Double, y: Double, speedX: Double, speedY: Double
        let life: Double, size: Double, colour: RGB
        var age = 0.0, angle: Double, spin: Double
    }

    /// How a stage flies.
    private struct Flight {
        /// What blows past it, so it seems to fly.
        let wind: Spot
        let home: Spot, start: Spot
        /// Seconds until it is there.
        let arrival: Double
        /// Seconds that its trail stays.
        let trail: Double
        let starlight: Double
    }
    private var flight: Flight {
        switch stage {
        case .stardust: Flight(wind: Spot(0, 0), home: Spot(195, 180), start: Spot(-50, 120), arrival: 2.4, trail: 0, starlight: 1)
        case .meteor: Flight(wind: Spot(250, -230), home: Spot(160, 212), start: Spot(440, -90), arrival: 0.9, trail: 0.42, starlight: 1)
        case .comet: Flight(wind: Spot(205, -185), home: Spot(158, 212), start: Spot(440, -80), arrival: 1.3, trail: 0.95, starlight: 0.95)
        case .brightComet: Flight(wind: Spot(125, -115), home: Spot(190, 186), start: Spot(450, 60), arrival: 1.1, trail: 1.05, starlight: 0.8)
        case .starShard: Flight(wind: Spot(210, -185), home: Spot(170, 205), start: Spot(440, -90), arrival: 0.7, trail: 0.5, starlight: 0.55)
        case .crystal: Flight(wind: Spot(0, 0), home: Spot(195, 182), start: Spot(195, -110), arrival: 1.8, trail: 0.9, starlight: 0.3)
        case .dawnCrystal: Flight(wind: Spot(0, 0), home: Spot(195, 178), start: Spot(195, 470), arrival: 2, trail: 0.75, starlight: 0.12)
        }
    }

    public init(stage: Stage, crystal: Crystal = Crystal(), rays: Int = 0, suns: Int = 0, seed: UInt64 = 7) {
        self.stage = stage
        self.crystal = crystal
        self.rays = rays
        self.suns = suns
        var dice = Dice(seed: seed)
        stars = (0..<75).map { _ in
            Star(x: dice.roll() * Self.width, y: dice.roll() * 330, size: 0.5 + dice.roll() * 1.1, light: 0.3 + dice.roll() * 0.7, depth: 0.25 + dice.roll() * 0.75, phase: dice.roll() * turn)
        }
        self.dice = dice
    }

    // MARK: Moving

    /// Moves everything on. A long gap, such as while the app was closed, counts as a short one.
    public mutating func step(_ seconds: Double) {
        let seconds = limit(seconds, 0, 0.05)
        guard seconds > 0 else { return }
        time += seconds
        let flight = flight, spot = place(), before = last ?? spot
        let speed = Spot((spot.x - before.x) / seconds, (spot.y - before.y) / seconds)
        for index in stars.indices {
            stars[index].x += flight.wind.x * 0.16 * stars[index].depth * seconds
            stars[index].y += flight.wind.y * 0.16 * stars[index].depth * seconds
            if stars[index].x > Self.width + 4 { stars[index].x = -4 }
            if stars[index].y < -4 { stars[index].y = 330 }
        }
        for index in trails.indices {
            for puff in trails[index].indices {
                trails[index][puff].age += seconds
                trails[index][puff].x += flight.wind.x * seconds
                trails[index][puff].y += flight.wind.y * seconds
            }
            trails[index].removeAll { $0.age >= flight.trail }
        }
        leaveTrail(from: before, to: spot, wind: flight.wind, seconds)
        for index in bits.indices {
            bits[index].age += seconds
            bits[index].x += bits[index].speedX * seconds
            bits[index].y += bits[index].speedY * seconds
            bits[index].angle += bits[index].spin * seconds
        }
        bits.removeAll { $0.age >= $0.life }
        shed(at: spot, speed: speed, wind: flight.wind, seconds)
        last = spot
    }

    private mutating func place() -> Spot {
        let flight = flight, arrived = easeOut(time / flight.arrival), away: Spot
        switch stage {
        case .stardust: away = Spot(sin(time * 0.5) * 26, sin(time * 0.8) * 10)
        case .meteor: away = Spot(sin(time * 1.3) * 22 + sin(time * 41) * 1.1, sin(time * 1.7 + 1) * 15 + cos(time * 37) * 1.1)
        case .comet: away = Spot(sin(time * 0.95) * 40, sin(time * 1.9) * 19)
        case .brightComet: away = Spot(cos(time * 1.7) * 82, sin(time * 1.7) * 48)
        case .starShard:
            if time > dart.next {
                dart.from = dart.to
                dart.to = Spot(dice.roll(-62, 70), dice.roll(-46, 42))
                if hypot(dart.to.x - dart.from.x, dart.to.y - dart.from.y) < 60 { dart.to.x = dart.from.x > 0 ? -60 : 62 }
                dart.start = time
                dart.next = time + 1.15
            }
            let part = easeOut((time - dart.start) / 0.55)
            away = Spot(mix(dart.from.x, dart.to.x, part), mix(dart.from.y, dart.to.y, part) + sin(time * 3) * 3)
        case .crystal: away = Spot(0, sin(time * 1.1) * 11)
        case .dawnCrystal: away = Spot(0, sin(time * 0.9) * 9)
        }
        return Spot(mix(flight.start.x, flight.home.x + away.x, arrived), mix(flight.start.y, flight.home.y + away.y, arrived))
    }

    private mutating func leaveTrail(from before: Spot, to spot: Spot, wind: Spot, _ seconds: Double) {
        // 300 in every second, so it looks the same at 60 and at 120 pictures a second.
        owed += seconds * 300
        let count = Int(owed)
        owed -= Double(count)
        for index in 0..<count {
            // Each one is as old as it would be, and the wind had it for as long. So there are no gaps when pictures are dropped.
            let part = Double(index + 1) / Double(count), age = (1 - part) * seconds, moment = time - age
            let x = mix(before.x, spot.x, part) + wind.x * age, y = mix(before.y, spot.y, part) + wind.y * age
            switch stage {
            case .stardust: break
            case .meteor, .comet, .starShard: trails[0].append(Puff(x: x, y: y, age: age))
            case .brightComet:
                let side = sin(moment * 8) * 9
                trails[0].append(Puff(x: x + side * 0.7, y: y + side * 0.7, age: age))
                trails[1].append(Puff(x: x - side * 0.7, y: y - side * 0.7, age: age))
            case .crystal:
                let angle = moment * 2.1
                trails[0].append(Puff(x: x + cos(angle) * 76, y: y + sin(angle) * 20 - 8, age: age, front: sin(angle) > 0))
            case .dawnCrystal:
                for moon in 0..<3 {
                    let angle = moment * 1.25 + Double(moon) * turn / 3
                    trails[moon].append(Puff(x: x + cos(angle) * 94, y: y + sin(angle) * 27 + 4, age: age, front: sin(angle) > 0))
                }
            }
        }
    }

    /// Adds what a stage leaves behind it.
    private mutating func shed(at spot: Spot, speed: Spot, wind: Spot, _ seconds: Double) {
        func every(_ kind: Bit.Kind, _ rate: Double, _ make: (inout Dice) -> Bit) {
            due[kind, default: 0] += rate * seconds
            while due[kind, default: 0] >= 1 {
                due[kind, default: 0] -= 1
                var bit = make(&dice)
                // Some of them came earlier than this very moment.
                bit.age = dice.roll() * seconds
                bit.x += bit.speedX * bit.age
                bit.y += bit.speedY * bit.age
                bits.append(bit)
            }
        }
        /// Around the comet, with the wind and a little to the side.
        func near(_ dice: inout Dice, _ kind: Bit.Kind, wind part: ClosedRange<Double>, aside: Double, life: ClosedRange<Double>, size: ClosedRange<Double>, _ colour: RGB = .white) -> Bit {
            Bit(kind: kind, x: spot.x + dice.roll(-8, 8), y: spot.y + dice.roll(-8, 8),
                speedX: wind.x * dice.roll(part.lowerBound, part.upperBound) + dice.roll(-aside, aside), speedY: wind.y * dice.roll(part.lowerBound, part.upperBound) + dice.roll(-aside, aside),
                life: dice.roll(life.lowerBound, life.upperBound), size: dice.roll(size.lowerBound, size.upperBound), colour: colour, angle: dice.roll() * turn, spin: dice.roll(-3.5, 3.5))
        }
        switch stage {
        case .stardust: break
        case .meteor:
            every(.ember, 46) { near(&$0, .ember, wind: 0.5...1.2, aside: 35, life: 0.3...0.9, size: 1...2.6, $0.roll() < 0.5 ? RGB(0xFFB25E) : RGB(0xFF7A45)) }
            every(.smoke, 16) { near(&$0, .smoke, wind: 0.42...0.42, aside: 0, life: 1.25...1.25, size: 10...17, RGB(0x8A6A80)) }
        case .comet:
            every(.ember, 30) { near(&$0, .ember, wind: 0.6...1.1, aside: 15, life: 0.6...1.3, size: 0.8...1.9, RGB(0xFFE3B0)) }
        case .brightComet:
            every(.star, 22) { near(&$0, .star, wind: 0.6...0.6, aside: 18, life: 0.6...1.4, size: 2.5...6.5) }
        case .starShard:
            every(.shard, 6 + hypot(speed.x, speed.y) * 0.09) {
                var bit = near(&$0, .shard, wind: 0.6...0.6, aside: 30, life: 0.6...1.2, size: 3...7, $0.roll() < 0.12 ? .white : RGB(0xD3DCFF))
                bit.speedX -= speed.x * 0.12
                bit.speedY -= speed.y * 0.12
                return bit
            }
            every(.star, 7) { near(&$0, .star, wind: 0.5...0.5, aside: 0, life: 0.9...0.9, size: 2...5) }
        case .crystal:
            every(.star, 9) {
                var bit = near(&$0, .star, wind: 0...0, aside: 4, life: 1...2.1, size: 2...6.5)
                (bit.x, bit.y, bit.speedY) = (spot.x + $0.roll(-60, 60), spot.y + $0.roll(-60, 60), $0.roll(8, 24))
                return bit
            }
        case .dawnCrystal:
            every(.mote, 16) {
                var bit = near(&$0, .mote, wind: 0...0, aside: 6, life: 1.5...3, size: 1.2...2.8, RGB(0xFFF3CF))
                (bit.x, bit.y, bit.speedY) = (spot.x + $0.roll(-115, 115), spot.y + $0.roll(20, 150), -$0.roll(18, 48))
                return bit
            }
            every(.star, 6) {
                var bit = near(&$0, .star, wind: 0...0, aside: 0, life: 1.4...1.4, size: 3...8)
                (bit.x, bit.y, bit.speedY) = (spot.x + $0.roll(-85, 85), spot.y + $0.roll(-70, 70), -10)
                return bit
            }
            if time > 1.4 {
                every(.ring, 0.5) {
                    var bit = near(&$0, .ring, wind: 0...0, aside: 0, life: 2.3...2.3, size: 150...150)
                    (bit.x, bit.y) = (spot.x, spot.y)
                    return bit
                }
            }
        }
    }

    // MARK: Drawing

    public var marks: [Mark] {
        let flight = flight
        var marks = stars.map { star -> Mark in
            let light = isDay ? 0 : star.light * flight.starlight * (0.75 + 0.25 * sin(time * 2 + star.phase)), long = flight.wind.x / 250
            guard long > 0 else { return .disc(.white, at: Spot(star.x, star.y), radius: star.size, opacity: light) }
            return .line(.white, from: Spot(star.x, star.y), to: Spot(star.x + 9 * long * star.depth, star.y - 8 * long * star.depth), width: star.size * 1.2, opacity: light)
        }
        marks += Self.finished(suns, time: time)
        guard let spot = last else { return marks }
        for bit in bits where bit.kind == .smoke {
            let part = bit.age / bit.life
            marks.append(.light(bit.colour, at: Spot(bit.x, bit.y), radius: bit.size * (1 + part * 1.3), opacity: 0.17 * (1 - part), adds: false))
        }
        switch stage {
        case .meteor: marks += trail(0, RGB(0xFF5A2C), 26, 5, 0.22) + trail(0, RGB(0xFFB45E), 15, 2, 0.16)
        case .comet: marks += trail(0, RGB(0xFF8A4C), 31, 5, 0.1) + trail(0, RGB(0xFFC66E), 19, 2, 0.1)
        case .brightComet: marks += trail(0, RGB(0x6F9FFF), 25, 4, 0.1) + trail(1, RGB(0xFFAE78), 22, 4, 0.1) + trail(0, .white, 9, 1, 0.07)
        case .starShard: marks += trail(0, RGB(0xA9B9FF), 26, 4, 0.17) + trail(0, .white, 12, 1, 0.12)
        default: break
        }
        marks += company(front: false)
        marks += Self.body(stage, at: spot, size: rays > 0 ? 0.84 : 1, time: time, crystal: crystal)
        marks += company(front: true)
        if stage == .crystal, time.truncatingRemainder(dividingBy: 3.4) < 0.9 {
            let shine = 16 * sin(time.truncatingRemainder(dividingBy: 3.4) / 0.9 * .pi)
            marks.append(.star(.white, at: Spot(spot.x - 17, spot.y - 34), radius: shine, turn: 0, bend: 0.16, opacity: 1))
        }
        return marks + bits.compactMap(mark)
    }

    private func trail(_ index: Int, _ colour: RGB, _ start: Double, _ end: Double, _ opacity: Double, front: Bool? = nil) -> [Mark] {
        let life = flight.trail
        return trails[index].compactMap { puff in
            if let front, puff.front != front { return nil }
            let part = puff.age / life
            return .light(colour, at: Spot(puff.x, puff.y), radius: mix(start, end, part), opacity: opacity * (1 - part) * (1 - part), adds: front == nil)
        }
    }

    /// What goes around a crystal: behind it, or in front of it.
    private func company(front: Bool) -> [Mark] {
        switch stage {
        case .crystal:
            var marks = trail(0, .white, 7, 1.5, 0.55, front: front)
            if let newest = trails[0].last, newest.front == front { marks.append(.star(.white, at: Spot(newest.x, newest.y), radius: 9, turn: 0, bend: 0.16, opacity: 1)) }
            return marks
        case .dawnCrystal:
            // Those that were earned take the place of the three that fly around it.
            if rays > 0 { return front || last == nil ? [] : crystal.around(last ?? Spot(195, 185), rays, time: time) }
            return (0..<3).flatMap { moon -> [Mark] in
                var marks = trail(moon, RGB(0xFFF4D6), 9, 2, 0.42, front: front)
                guard let newest = trails[moon].last, newest.front == front else { return marks }
                let place = Double(moon), angle = time * 1.25 + place * turn / 3
                let near = (sin(angle) + 1) / 2
                marks += Solid.gem.marks(at: Spot(newest.x, newest.y), size: mix(9, 15, near), turned: time * 2 + place, leaning: 0.2, tilted: 0.2, crystal.look, edge: 0.6)
                return marks
            }
        default: return []
        }
    }

    private func mark(_ bit: Bit) -> Mark? {
        let part = bit.age / bit.life, spot = Spot(bit.x, bit.y), swell = sin(part * .pi)
        switch bit.kind {
        case .smoke: return nil
        case .ember: return .light(bit.colour, at: spot, radius: bit.size * 2.6, opacity: 1 - part, adds: true)
        case .mote: return .light(bit.colour, at: spot, radius: bit.size * 2.6, opacity: swell, adds: false)
        case .star: return .star(bit.colour, at: spot, radius: bit.size * (0.5 + 0.5 * swell), turn: 0, bend: 0.16, opacity: swell)
        case .shard:
            let corners = [Spot(0, -bit.size), Spot(bit.size * 0.5, bit.size * 0.2), Spot(-bit.size * 0.4, bit.size * 0.7)]
            return .shape(corners.map { Spot(bit.x + $0.x * cos(bit.angle) - $0.y * sin(bit.angle), bit.y + $0.x * sin(bit.angle) + $0.y * cos(bit.angle)) },
                          bit.colour, opacity: 1 - part, edge: 0, width: 0)
        case .ring:
            let radius = mix(50, bit.size, easeOut(part))
            return .ring(bit.colour, at: spot, across: radius, up: radius, width: mix(3, 0.6, part), opacity: 0.55 * (1 - part) * limit(part * 5))
        }
    }

    /// The comet itself, without what follows it.
    static func body(_ stage: Stage, at spot: Spot, size: Double, time: Double, crystal: Crystal = Crystal()) -> [Mark] {
        func light(_ colour: UInt32, _ radius: Double, _ opacity: Double, adds: Bool = false, x: Double = 0, y: Double = 0) -> Mark {
            .light(RGB(colour), at: Spot(spot.x + x * size, spot.y + y * size), radius: radius * size, opacity: opacity, adds: adds)
        }
        switch stage {
        case .stardust:
            func dust(front: Bool) -> [Mark] {
                (0..<20).compactMap { index in
                    let angle = time * (0.55 + Double(index % 5) * 0.09) + Double(index) * 2.4, radius = 34 + Double(index % 7) * 5.5, depth = sin(angle)
                    guard (depth > 0) == front else { return nil }
                    return .disc(RGB(0xC5C8EA), at: Spot(spot.x + cos(angle) * radius * size, spot.y + (depth * radius * 0.36 + cos(angle) * radius * 0.2) * size),
                                 radius: (1 + Double(index % 3) * 0.55) * size, opacity: mix(0.3, 0.95, (depth + 1) / 2))
                }
            }
            var marks = [light(0x8F94C9, 62, 0.4)]
            marks += dust(front: false)
            marks += Solid.rock.marks(at: spot, size: 25 * size, turned: time * 0.55, leaning: 0.4 + time * 0.22, tilted: 0, .stone)
            marks += dust(front: true)
            return marks
        case .meteor:
            var marks = [light(0xFF8A4D, 74, 0.6 + sin(time * 23) * 0.06, adds: true)]
            marks += Solid.rock.marks(at: spot, size: 24 * size, turned: time * 2.6, leaning: time * 1.7, tilted: 0, .hot)
            marks.append(light(0xFFB070, 24, 0.55, adds: true, x: -9, y: 9))
            return marks
        case .comet:
            return [light(0xFFB468, 92, 0.55 + sin(time * 5) * 0.05, adds: true), light(0xFFE0A8, 46, 0.8, adds: true),
                    .disc(RGB(0xFFD79A), at: spot, radius: 20 * size, opacity: 1), light(0xFFFBEE, 24, 1, x: -3, y: 3)]
        case .brightComet:
            return [light(0xA9C8FF, 104, 0.6 + sin(time * 7) * 0.08, adds: true), .disc(RGB(0xEAF3FF), at: spot, radius: 20 * size, opacity: 1), light(0xFFFFFF, 34, 1),
                    .star(.white, at: spot, radius: (33 + sin(time * 9) * 5) * size, turn: 0, bend: 0.16, opacity: 0.7)]
        case .starShard:
            return [light(0xDFE4FF, 96, 0.7)] + Solid.gem.marks(at: spot, size: 45 * size, turned: time * 3.4, leaning: 0.25, tilted: 0.82, .lilac, edge: 0.5)
        case .crystal:
            return [light(0xFFFFFF, 118, 0.6)] + Solid.gem.marks(at: spot, size: 72 * size, turned: time * 0.85, leaning: 0.2, tilted: sin(time * 0.8) * 0.05, .ice, edge: 0.6)
        case .dawnCrystal:
            var marks = (0..<16).map { index -> Mark in
                let place = Double(index), long: Double = index % 2 == 0 ? 124 : 96
                let swell = sin(time * 2 + place * 1.7) * 12
                return .ray(at: spot, angle: place * turn / 16 + time * 0.13, length: (long + swell) * size, width: 6.8 * size, opacity: 0.75)
            }
            marks.append(light(0xFFF6DF, 134 + sin(time * 1.8) * 8, 0.95))
            marks += Solid.gem.marks(at: spot, size: 79 * size, turned: time * 0.7, leaning: 0.2, tilted: sin(time * 0.7) * 0.04, crystal.look, edge: 0.7)
            return marks
        }
    }

    /// One picture from the middle of its flight, for Reduce Motion: nothing moves, but the trail is there.
    public static func still(_ stage: Stage, crystal: Crystal = Crystal(), rays: Int = 0, suns: Int = 0, isDay: Bool = false) -> [Mark] {
        var scene = CometScene(stage: stage, crystal: crystal, rays: rays, suns: suns)
        scene.isDay = isDay
        for _ in 0..<250 { scene.step(1 / 60) }
        return scene.marks
    }

    /// Every finished crystal shines in the sky for good. There is room for eight: more than eight years.
    static func finished(_ suns: Int, time: Double) -> [Mark] {
        // At the sides, clear of the small crystals and of the button at the top.
        let places = [Spot(350, 150), Spot(42, 100), Spot(28, 166), Spot(362, 214), Spot(46, 232), Spot(344, 276), Spot(30, 296), Spot(358, 330)]
        return places.prefix(suns).enumerated().flatMap { index, spot -> [Mark] in
            let crystal = Crystal(index), beat = time * 1.6 + Double(index) * 2
            let light = 0.75 + 0.25 * sin(beat)
            var marks: [Mark] = [.light(crystal.shine, at: spot, radius: 34, opacity: light, adds: false), .star(.white, at: spot, radius: 17 * light, turn: 0, bend: 0.16, opacity: 0.95)]
            marks += Solid.gem.marks(at: spot, size: 7, turned: time * 0.7, leaning: 0.2, tilted: 0, crystal.look, edge: 0.5)
            return marks
        }
    }

    /// Small, for a round picture 44 wide.
    public static func small(_ stage: Stage) -> [Mark] {
        guard stage != .stardust, stage < .crystal else { return body(stage, at: Spot(22, 22), size: stage < .crystal ? 0.32 : 0.21, time: 1.2) }
        let colour = switch stage {
        case .meteor: RGB(0xFF8A4D)
        case .comet: RGB(0xFFC27A)
        case .brightComet: RGB(0xCFE0FF)
        default: RGB(0xDFE4FF)
        }
        let trail = (0..<26).map { index -> Mark in
            let step = Double(index)
            return .light(colour, at: Spot(19 + step * 0.9, 25 - step * 0.8), radius: 8 - step * 0.24, opacity: 0.3 * (1 - step / 26), adds: false)
        }
        return trail + body(stage, at: Spot(19, 25), size: 0.32, time: 1.2)
    }
}
