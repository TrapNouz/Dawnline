import Foundation

/// Reaching level 50, once: night falls, the crystal becomes a comet, crosses the whole screen, dives behind the hill,
/// rises like the sun and breaks open into the Dawn Crystal. About five seconds. Drawn 390 wide and as high as the screen is.
public struct DawnMoment: Sendable {
    public static let width = 390.0

    /// The film of the whole thing. The moment begins a little into it, with the crystal hanging in its sky.
    private enum Cue { static let begin = 1.15, go = 2.05, down = 3.95, rise = 4.35, open = 5.25, words = 5.75, calm = 7.0 }

    /// Seconds until the crystal breaks open.
    public static let opensAfter = Cue.open - Cue.begin

    public let height: Double
    private var time = Cue.begin
    private var dice = Dice(seed: 50)
    private var stars: [(spot: Spot, size: Double, light: Double, phase: Double)]
    private var bits: [Bit] = []
    private var trail: [Puff] = []
    private var rings: [Ring] = []
    private var done: Set<Int> = []

    private struct Bit: Sendable {
        enum Kind: Sendable { case spark, shard, mote }
        let kind: Kind
        var x: Double, y: Double, speedX: Double, speedY: Double
        let life: Double, size: Double, colour: RGB, weight: Double
        var age = 0.0, angle: Double, spin: Double
    }
    private struct Puff: Sendable { let spot: Spot, born: Double }
    private struct Ring: Sendable { let spot: Spot, from: Double, to: Double, colour: RGB; var time: Double }

    /// `isOver` begins at the end, for Reduce Motion.
    public init(height: Double, isOver: Bool = false) {
        self.height = height
        var dice = Dice(seed: 49)
        stars = (0..<150).map { _ in (Spot(dice.roll() * Self.width, dice.roll() * height * 0.85), 0.5 + dice.roll() * 1.2, 0.3 + dice.roll() * 0.7, dice.roll() * turn) }
        if isOver { time = Cue.calm + 1 }
    }

    /// How far the words and the button are, 0 to 1.
    public var words: Double { easeOut((time - Cue.words) / 0.5) }
    public var button: Double { easeOut((time - Cue.words - 0.45) / 0.5) }

    private var centre: Double { height * 0.36 }
    private static func swing(_ time: Double) -> Double { time <= 0 ? 0 : 1 - exp(-6 * time) * cos(10 * time) }
    private func ease(_ from: Double, _ to: Double) -> Double { easeBoth((time - from) / (to - from)) }

    // MARK: Moving

    public mutating func step(_ seconds: Double) {
        let seconds = limit(seconds, 0, 0.05)
        guard seconds > 0 else { return }
        time += seconds
        for index in rings.indices { rings[index].time += seconds }
        rings.removeAll { $0.time >= 1.1 }
        trail.removeAll { time - $0.born >= 0.62 }
        for index in bits.indices {
            bits[index].age += seconds
            bits[index].speedY += bits[index].weight * seconds
            bits[index].speedX *= 1 - seconds * 1.2
            bits[index].speedY *= 1 - seconds * 1.2
            bits[index].x += bits[index].speedX * seconds
            bits[index].y += bits[index].speedY * seconds
            bits[index].angle += bits[index].spin * seconds
        }
        bits.removeAll { $0.age >= $0.life }

        if time < Cue.go { gather(seconds) } else if time < Cue.down + 0.05 { fly(seconds) }
        if time > Cue.open + 0.4 {
            for _ in 0..<dice.count(15, seconds) {
                add(.mote, Spot(195 + dice.roll(-150, 150), centre + dice.roll(10, 220)), Spot(dice.roll(-6, 6), -dice.roll(18, 46)), life: 1.5...3, size: 1...2.2, RGB(0xFFF3CF))
            }
        }
        once(1, at: Cue.go) { $0.burst(from: Spot(195, 226), 22, 240, [RGB(0xCFE4FF), .white, RGB(0x93C4FF)], weight: 40) }
        once(2, at: Cue.down - 0.03) { $0.rings.append(Ring(spot: Spot(195, $0.height * 0.8), from: 30, to: 240, colour: RGB(0xFFB58A), time: 0)) }
        once(3, at: Cue.open) { moment in
            moment.burst(from: Spot(195, moment.centre + 4), 26, 330, [RGB(0xCFE4FF), RGB(0x93C4FF), .white], .shard, away: 84, weight: 260)
            moment.burst(from: Spot(195, moment.centre), 34, 300, Crystal().lights, away: 96, weight: 60)
            for (index, colour) in [RGB.white, RGB(0xFFC46B), RGB(0xFF9A78)].enumerated() {
                moment.rings.append(Ring(spot: Spot(195, moment.centre), from: 104, to: 200 + Double(index) * 95, colour: colour, time: -Double(index) * 0.13))
            }
        }
    }

    private mutating func once(_ cue: Int, at moment: Double, _ act: (inout DawnMoment) -> Void) {
        guard time >= moment, done.insert(cue).inserted else { return }
        act(&self)
    }

    private mutating func add(_ kind: Bit.Kind, _ spot: Spot, _ speed: Spot, life: ClosedRange<Double>, size: ClosedRange<Double>, _ colour: RGB, weight: Double = 0) {
        bits.append(Bit(kind: kind, x: spot.x, y: spot.y, speedX: speed.x, speedY: speed.y, life: dice.roll(life.lowerBound, life.upperBound), size: dice.roll(size.lowerBound, size.upperBound),
                        colour: colour, weight: weight, angle: dice.roll() * turn, spin: dice.roll(-3.5, 3.5)))
    }

    private mutating func burst(from spot: Spot, _ count: Int, _ speed: Double, _ colours: [RGB], _ kind: Bit.Kind = .spark, away: Double = 0, weight: Double) {
        for _ in 0..<count {
            let angle = dice.roll() * turn, fast = speed * dice.roll(0.25, 1)
            // From its edge, not from in front of it.
            add(kind, Spot(spot.x + cos(angle) * away * 0.72, spot.y + sin(angle) * away), Spot(cos(angle) * fast, sin(angle) * fast), life: 0.6...1.5, size: 2...5,
                colours[min(colours.count - 1, Int(dice.roll() * Double(colours.count)))], weight: weight)
        }
    }

    /// The light around the crystal is drawn into it.
    private mutating func gather(_ seconds: Double) {
        guard ease(1.35, Cue.go) > 0.1 else { return }
        let spot = crystal
        for _ in 0..<dice.count(60, seconds) {
            let angle = dice.roll() * turn, away = dice.roll(50, 110)
            add(.spark, Spot(spot.x + cos(angle) * away, spot.y + sin(angle) * away), Spot(-cos(angle) * away * 1.8, -sin(angle) * away * 1.8), life: 0.5...0.5, size: 1...2.4, RGB(0xD6E8FF))
        }
    }

    private mutating func fly(_ seconds: Double) {
        let spot = way(time)
        for _ in 0..<dice.count(110, seconds) {
            add(.spark, Spot(spot.x + dice.roll(-7, 7), spot.y + dice.roll(-7, 7)), Spot(dice.roll(-35, 35), dice.roll(-35, 35)), life: 0.4...1, size: 1.2...3,
                Crystal().lights[min(4, Int(dice.roll() * 5))], weight: 70)
        }
        let count = max(1, Int((seconds * 600).rounded()))
        for index in 1...count {
            let moment = time - seconds * (1 - Double(index) / Double(count))
            if moment > Cue.go { trail.append(Puff(spot: way(moment), born: moment)) }
        }
    }

    /// Where the crystal hangs before it goes.
    private var crystal: Spot {
        let part = ease(1.35, Cue.go)
        return Spot(195 + sin(time * 64) * part * 2.6, 182 + sin(time * 1.1) * 11 * (1 - part) + part * 44)
    }

    /// Across the whole screen, faster and faster, and down behind the hill.
    private func way(_ moment: Double) -> Spot {
        let points = [Spot(195, 226), Spot(70, height * 0.5), Spot(190, height * 0.63), Spot(352, height * 0.44), Spot(300, height * 0.14), Spot(130, height * 0.1),
                      Spot(42, height * 0.34), Spot(120, height * 0.62), Spot(195, height * 0.97)]
        let along = limit((moment - Cue.go) / (Cue.down - Cue.go)), place = mix(along * along, along, 0.45) * Double(points.count - 1)
        let index = min(points.count - 2, Int(place)), part = place - Double(index)
        func smooth(_ value: (Spot) -> Double) -> Double {
            let a = value(points[max(0, index - 1)]), b = value(points[index]), c = value(points[index + 1]), d = value(points[min(points.count - 1, index + 2)])
            let first = 2 * b + (c - a) * part, second = (2 * a - 5 * b + 4 * c - d) * part * part, third = (3 * b - a - 3 * c + d) * part * part * part
            return 0.5 * (first + second + third)
        }
        return Spot(smooth(\.x), smooth(\.y))
    }

    // MARK: Showing

    public struct Look: Sendable {
        public var top: RGB, bottom: RGB, hill: RGB
        public var starlight: Double, glow: Double
        /// Where the hill is highest, about.
        public var ground: Double
    }

    /// The colours of the moment.
    public var look: Look {
        func key(_ time: Double, _ top: UInt32, _ bottom: UInt32, _ hill: UInt32, stars: Double, glow: Double, ground: Double) -> (Double, Look) {
            (time, Look(top: RGB(top), bottom: RGB(bottom), hill: RGB(hill), starlight: stars, glow: glow, ground: ground))
        }
        let low = height * 0.8
        let keys = [key(1.25, 0x5A86D6, 0xF6C1A8, 0xFFFFFF, stars: 0.3, glow: 0, ground: 342), key(1.95, 0x060817, 0x191C44, 0x0B0D22, stars: 1, glow: 0, ground: low),
                    key(3.2, 0x0A0D2C, 0x3B2F6B, 0x0D0F29, stars: 1, glow: 0.06, ground: low), key(4, 0x141A4A, 0xA3577F, 0x1B1636, stars: 0.9, glow: 0.45, ground: low),
                    key(4.6, 0x2B3F8F, 0xF08D7C, 0x5B3A4E, stars: 0.5, glow: 1, ground: low), key(5.5, 0x8DBCF5, 0xFFDFB4, 0xFFFAF3, stars: 0.14, glow: 0.7, ground: low),
                    key(7, 0x8DBCF5, 0xFFDFB4, 0xFFFAF3, stars: 0.12, glow: 0.5, ground: low)]
        guard let next = keys.firstIndex(where: { $0.0 > time }) else { return keys[keys.count - 1].1 }
        guard next > 0 else { return keys[0].1 }
        let (from, a) = keys[next - 1], (to, b) = keys[next], part = ease(from, to)
        return Look(top: a.top.mixed(with: b.top, by: part), bottom: a.bottom.mixed(with: b.bottom, by: part), hill: a.hill.mixed(with: b.hill, by: part),
                    starlight: mix(a.starlight, b.starlight, part), glow: mix(a.glow, b.glow, part), ground: mix(a.ground, b.ground, part))
    }

    /// In the sky, behind the hill.
    public var behind: [Mark] {
        let look = look
        var marks: [Mark] = stars.map { .disc(.white, at: $0.spot, radius: $0.size, opacity: limit($0.light * look.starlight * (0.7 + 0.3 * sin(time * 2.4 + $0.phase)))) }
        if look.glow > 0 {
            marks += [.light(RGB(0xFF9A78), at: Spot(195, look.ground + 8), radius: 300, opacity: look.glow, adds: false), .light(RGB(0xFFF0C9), at: Spot(195, look.ground + 8), radius: 150, opacity: look.glow, adds: false)]
        }
        if time > Cue.open - 0.05 { marks += rays(Self.swing((time - Cue.open) * 1.4)) }
        if time >= Cue.rise { marks += rising(look) }
        for puff in trail {
            let left = 1 - (time - puff.born) / 0.62
            marks.append(.light(Crystal().lights[min(4, max(0, Int((1 - left) * 5)))], at: puff.spot, radius: 34.5 * left + 4, opacity: 0.12 * left, adds: false))
        }
        for puff in trail {
            let left = 1 - (time - puff.born) / 0.62
            marks.append(.disc(Crystal().lights[min(4, max(0, Int((1 - left) * 5)))], at: puff.spot, radius: 15 * left, opacity: 0.42 * left * left))
        }
        for puff in trail {
            let left = 1 - (time - puff.born) / 0.62
            marks.append(.disc(.white, at: puff.spot, radius: 6.9 * left, opacity: 0.6 * left * left))
        }
        if time < Cue.go { marks += waiting } else if time < Cue.down + 0.05 {
            let spot = way(time)
            marks += [.light(RGB(0xFFD9A8), at: spot, radius: 86, opacity: 0.75, adds: false), .light(.white, at: spot, radius: 42, opacity: 1, adds: false)]
            marks += Solid.gem.marks(at: spot, size: 22, turned: time * 9, leaning: 0.3, tilted: time * 5, .dawn, edge: 0.7)
        }
        return time < Cue.open ? marks + flying : marks
    }

    /// Over the hill, once it is open.
    public var front: [Mark] { time < Cue.open ? [] : flying }

    private var waiting: [Mark] {
        let part = ease(1.35, Cue.go), spot = crystal
        var marks: [Mark] = [.light(.white, at: spot, radius: mix(118, 74, part), opacity: mix(0.6, 1, part), adds: false)]
        marks += Solid.gem.marks(at: spot, size: mix(72, 24, part), turned: time * 0.85 + part * part * 6, leaning: 0.2, tilted: sin(time * 0.8) * 0.05, .ice, edge: 0.6)
        marks.append(.light(.white, at: spot, radius: 34 * part, opacity: part * 0.9, adds: false))
        return marks
    }

    private func rising(_ look: Look) -> [Mark] {
        let part = easeOut((time - Cue.rise) / (Cue.open - Cue.rise + 0.25)), float = time > Cue.open + 0.4 ? sin((time - Cue.open - 0.4) * 0.9) * 8 * ease(Cue.open + 0.4, Cue.open + 1.4) : 0
        let spot = Spot(195, mix(look.ground + 70, centre, part) + float), halo = Mark.light(RGB(0xFFF6DF), at: spot, radius: mix(90, 190, part) + sin(time * 1.8) * 8, opacity: 0.95, adds: false)
        guard time >= Cue.open else {
            // Closed still, and shaking more and more.
            let shake = ease(Cue.open - 0.45, Cue.open) * 3, size = mix(34, 82, part), flash = ease(Cue.open - 0.5, Cue.open) * 0.95
            let look = Solid.Look.ice.mixed(with: .dawn, by: ease(Cue.rise + 0.2, Cue.open))
            var marks = [halo]
            marks += Solid.gem.marks(at: Spot(spot.x + sin(time * 70) * shake, spot.y), size: size, turned: time * (1.2 + part * 3), leaning: 0.2, tilted: 0.03, look, edge: 0.6)
            marks.append(.light(.white, at: spot, radius: size * 1.5, opacity: flash, adds: false))
            return marks
        }
        let open = Self.swing((time - Cue.open) * 1.5), out = Self.swing((time - Cue.open - 0.1) * 1.2), flash = (1 - ease(Cue.open, Cue.open + 0.5)) * 0.95
        var marks = [halo]
        marks += moons(spot, out, front: false)
        marks += Solid.gem.marks(at: spot, size: mix(82, 96, open), turned: time * 0.7 + 4, leaning: 0.2, tilted: sin(time * 0.7) * 0.04, .dawn, edge: 0.7)
        marks.append(.light(.white, at: spot, radius: 190, opacity: flash, adds: false))
        marks += moons(spot, out, front: true)
        return marks
    }

    private func rays(_ part: Double) -> [Mark] {
        guard part > 0 else { return [] }
        return (0..<16).map { index -> Mark in
            let place = Double(index), long: Double = index % 2 == 0 ? 134 : 100
            let swell = sin(time * 2 + place * 1.7) * 12
            let length = (long + swell) * part * 1.25
            return .ray(at: Spot(195, centre), angle: place * turn / 16 + time * 0.13, length: length, width: 9.5, opacity: 0.8 * limit(part))
        }
    }

    private func moons(_ spot: Spot, _ part: Double, front: Bool) -> [Mark] {
        guard part > 0 else { return [] }
        let far = 98 * 1.18 * part
        return (0..<3).flatMap { moon -> [Mark] in
            let angle = time * 1.25 + Double(moon) * turn / 3
            guard (sin(angle) > 0) == front else { return [] }
            func place(_ angle: Double) -> Spot { Spot(spot.x + cos(angle) * far, spot.y + (sin(angle) * 28 + 4) * 1.18 * part) }
            var marks = (1..<9).map { step -> Mark in
                let back = Double(step), radius = (9 - back * 0.7) * 1.18
                return .light(RGB(0xFFF4D6), at: place(angle - back * 0.09), radius: radius, opacity: 0.2 * (1 - back / 9), adds: false)
            }
            // Larger when it is in front.
            let size = mix(9, 15, (sin(angle) + 1) / 2) * 1.18 * limit(part)
            marks += Solid.gem.marks(at: place(angle), size: size, turned: time * 2 + Double(moon), leaning: 0.2, tilted: 0.2, .dawn, edge: 0.6)
            return marks
        }
    }

    private var flying: [Mark] {
        var marks: [Mark] = []
        for bit in bits {
            let part = bit.age / bit.life, spot = Spot(bit.x, bit.y), shown = bit.kind == .mote ? sin(part * .pi) : 1 - part
            if bit.kind == .shard {
                func corner(_ x: Double, _ y: Double) -> Spot { Spot(bit.x + (x * cos(bit.angle) - y * sin(bit.angle)) * bit.size, bit.y + (x * sin(bit.angle) + y * cos(bit.angle)) * bit.size) }
                marks += [.shape([corner(0, -2.2), corner(1, 0.4), corner(-0.8, 1.4)], bit.colour, opacity: shown, edge: 0, width: 0),
                          .shape([corner(0, -2.2), corner(1, 0.4), corner(0, 0.2)], .white, opacity: shown * 0.55, edge: 0, width: 0)]
            } else {
                marks += [.light(bit.colour, at: spot, radius: bit.size * 3, opacity: shown * 0.5, adds: false),
                          .star(bit.kind == .mote ? RGB(0xFFFAF0) : bit.colour, at: spot, radius: bit.size * 1.9, turn: bit.angle * 0.3, bend: 0, opacity: shown)]
            }
        }
        for ring in rings where ring.time > 0 {
            let part = ring.time / 1.1, radius = mix(ring.from, ring.to, easeOut(part))
            marks.append(.ring(ring.colour, at: ring.spot, across: radius, up: radius, width: mix(7, 0.8, part), opacity: pow(1 - part, 1.5) * 0.75))
        }
        return marks
    }
}
