import Foundation

/// The comet that carries the highlight from one tab to another. The higher the stage, the stronger it is; the time is always the same.
/// x goes along the bar, and y is 0 in its middle.
public struct CometJump: Sendable {
    /// Where things are in the bar.
    public struct Places: Equatable, Sendable {
        public var tabs: [Double], tabWidth: Double
        public var bar: ClosedRange<Double>, plus: ClosedRange<Double>
        public init(tabs: [Double] = [0, 80, 160], tabWidth: Double = 80, bar: ClosedRange<Double> = 0...240, plus: ClosedRange<Double> = 300...362) {
            self.tabs = tabs
            self.tabWidth = tabWidth
            self.bar = bar
            self.plus = plus
        }
    }

    /// The highlight behind the chosen tab.
    public struct Highlight: Equatable, Sendable {
        public var x: Double, width: Double, height: Double, opacity: Double
        /// How far its light reaches, and how bright it is.
        public var glow: Double, light: Double
    }

    /// What a stage can do. Each row grows from Stardust to Crystal. Dawn Crystal is rarer, not louder.
    struct Power {
        var size: Double, hop: Double, trail: Double, width: Double
        var launch: Int, landing: Int, fast: Double, embers: Double
        var glow: Double, kick: Double, neighbours: Double, bar: Double, plus: Double, wash: Double
        var rings: [Double]

        static func of(_ stage: Stage) -> Power {
            switch stage {
            case .stardust: Power(size: 0.6, hop: 30, trail: 0.06, width: 3, launch: 0, landing: 2, fast: 80, embers: 6, glow: 0, kick: 2.5, neighbours: 0, bar: 0, plus: 0, wash: 0, rings: [])
            case .meteor: Power(size: 0.78, hop: 44, trail: 0.15, width: 7, launch: 4, landing: 7, fast: 150, embers: 30, glow: 0.35, kick: 5, neighbours: 0, bar: 0, plus: 0, wash: 0, rings: [])
            case .comet: Power(size: 0.92, hop: 56, trail: 0.23, width: 10, launch: 7, landing: 12, fast: 190, embers: 46, glow: 0.65, kick: 6.5, neighbours: 0.12, bar: 0.6, plus: 0, wash: 0, rings: [])
            case .brightComet: Power(size: 1.02, hop: 66, trail: 0.29, width: 10, launch: 10, landing: 17, fast: 215, embers: 52, glow: 0.85, kick: 7.5, neighbours: 0.25, bar: 1.2, plus: 0, wash: 0.16, rings: [44])
            case .starShard: Power(size: 1.1, hop: 72, trail: 0.32, width: 13, launch: 13, landing: 23, fast: 245, embers: 62, glow: 1, kick: 8, neighbours: 0.4, bar: 2, plus: 0, wash: 0.28, rings: [58])
            case .crystal: Power(size: 1.28, hop: 80, trail: 0.38, width: 16, launch: 17, landing: 30, fast: 270, embers: 80, glow: 1.25, kick: 9, neighbours: 0.65, bar: 3.2, plus: 3.2, wash: 0.42, rings: [56, 92])
            case .dawnCrystal: Power(size: 1.45, hop: 90, trail: 0.46, width: 19, launch: 9, landing: 16, fast: 310, embers: 120, glow: 1.6, kick: 10, neighbours: 0.9, bar: 4.6, plus: 4.8, wash: 0.6, rings: [96])
            }
        }
    }

    static let gather = 0.1, open = 0.42

    public let stage: Stage
    /// Which one, for the last stage.
    public let crystal: Crystal
    public var places: Places
    public private(set) var tab: Int
    let power: Power
    private var dice = Dice(seed: 11)
    private var clock = 0.0
    private var flight: Flight?
    private var trail: [Puff] = []
    /// The part of a puff that the last picture had no time for.
    private var owed = 0.0
    private var bits: [Bit] = []
    private var rings: [Ring] = []
    private var tabKicks = [Kick](repeating: Kick(), count: 3)
    private var barKick = Kick(), plusKick = Kick()
    private var glow = 0.0, wash = 0.0
    private var wave: Double?
    private var sweep: Double?

    private struct Flight: Sendable {
        let from: Int, to: Int, hop: Double, height: Double
        var time = 0.0, landed = 0
        var hops: Int { abs(to - from) }
        var side: Double { to > from ? 1 : -1 }
        var end: Double { CometJump.gather + hop * Double(hops) }
    }
    private struct Puff: Sendable { let x: Double, y: Double, born: Double }
    private struct Bit: Sendable {
        var x: Double, y: Double, speedX: Double, speedY: Double
        let life: Double, size: Double, colour: RGB
        var weight = 260.0, age = 0.0, angle: Double
    }
    private struct Ring: Sendable { let radius: Double, colour: RGB; var time: Double }
    /// A push that swings back.
    private struct Kick: Sendable {
        var time = 9.0, strength = 0.0
        var lift: Double { time > 0 && time < 0.8 ? strength * exp(-7 * time) * sin(time * 24) : 0 }
    }

    public init(stage: Stage, crystal: Crystal = Crystal(), tab: Int, places: Places = Places()) {
        self.stage = stage
        self.crystal = crystal
        self.tab = tab
        self.places = places
        power = .of(stage)
    }

    private var glowing: RGB { stage == .dawnCrystal ? crystal.glow : stage.glow }

    // MARK: Moving

    public var isMoving: Bool {
        flight != nil || !trail.isEmpty || !bits.isEmpty || !rings.isEmpty || wave != nil || sweep != nil || glow > 0 || wash > 0
            || (tabKicks + [barKick, plusKick]).contains { $0.time < 0.8 && $0.strength != 0 }
    }

    public mutating func jump(to new: Int) {
        guard new != tab, places.tabs.indices.contains(new), places.tabs.indices.contains(tab) else { return }
        let far = abs(new - tab) > 1
        flight = Flight(from: tab, to: new, hop: far ? 0.27 : 0.4, height: power.hop * (far ? 0.8 : 1))
        spray(at: Spot(places.tabs[tab], -12), power.launch)
        tab = new
        sweep = nil
    }

    /// A shine over the chosen tab, for the higher stages.
    public mutating func shine() { if stage >= .brightComet, flight == nil { sweep = 0 } }

    /// A new stage was reached: it lands once more, in its new form.
    public mutating func celebrate() { if flight == nil { land(on: tab, isLast: true) } }

    public mutating func step(_ seconds: Double) {
        let seconds = limit(seconds, 0, 0.04)
        guard seconds > 0 else { return }
        clock += seconds
        glow = max(0, glow - seconds * 2.4)
        wash = max(0, wash - seconds * 1.9)
        fly(seconds)
        for index in tabKicks.indices { tabKicks[index].time += seconds }
        barKick.time += seconds
        plusKick.time += seconds
        for index in rings.indices { rings[index].time += seconds }
        rings.removeAll { $0.time >= 0.6 }
        wave = wave.flatMap { $0 + seconds < 0.95 ? $0 + seconds : nil }
        if let time = sweep {
            sweep = time + seconds < 0.9 ? time + seconds : nil
            for _ in 0..<(stage >= .crystal ? dice.count(stage == .dawnCrystal ? 9 : 5, seconds) : 0) {
                let angle = dice.roll() * turn
                bits.append(Bit(x: places.tabs[tab] + cos(angle) * places.tabWidth * 0.46, y: sin(angle) * 24, speedX: 0, speedY: -26,
                                life: 0.8, size: dice.roll(1.9, 2.8), colour: colour(), weight: 0, angle: 0))
            }
        }
        trail.removeAll { clock - $0.born >= power.trail }
        for index in bits.indices {
            bits[index].age += seconds
            bits[index].speedY += bits[index].weight * seconds
            bits[index].x += bits[index].speedX * seconds
            bits[index].y += bits[index].speedY * seconds
            bits[index].angle += seconds * 5
        }
        bits.removeAll { $0.age >= $0.life }
    }

    private mutating func fly(_ seconds: Double) {
        guard var now = flight else { return }
        now.time += seconds
        // 360 in every second, on slow screens and on fast ones.
        owed += seconds * 360
        let count = Int(owed)
        owed -= Double(count)
        for index in 0..<count {
            let back = seconds * (1 - Double(index + 1) / Double(count))
            var earlier = now
            earlier.time -= back
            guard earlier.time > Self.gather, earlier.time < now.end else { continue }
            let spot = place(earlier)
            trail.append(Puff(x: spot.x, y: spot.y, born: clock - back))
        }
        let hop = min(now.hops, Int(((now.time - Self.gather) / now.hop).rounded(.down)))
        if hop > now.landed {
            now.landed = hop
            land(on: now.from + Int(now.side) * hop, isLast: hop == now.hops)
        }
        if now.time > Self.gather, now.time < now.end {
            let spot = place(now)
            for _ in 0..<dice.count(power.embers, seconds) {
                bits.append(Bit(x: spot.x + dice.roll(-4, 4), y: spot.y + dice.roll(-4, 4), speedX: -now.side * dice.roll(10, 60), speedY: dice.roll(-20, 40),
                                life: dice.roll(0.25, 0.6), size: dice.roll(1, 1.8 + rank * 0.3), colour: stage == .dawnCrystal ? colour() : glowing, angle: dice.roll() * turn))
            }
        }
        flight = now.time > now.end + Self.open * 1.6 ? nil : now
    }

    private mutating func land(on index: Int, isLast: Bool) {
        let part = isLast ? 1 : 0.45, x = places.tabs[index]
        spray(at: Spot(x, -14), Int((Double(power.landing) * part).rounded()))
        for other in tabKicks.indices {
            let away = Double(abs(other - index))
            if away == 0 { tabKicks[other] = Kick(time: 0, strength: power.kick * part) }
            // The wave reaches those next to it a moment later, and lifts them.
            else if power.neighbours > 0 { tabKicks[other] = Kick(time: -away * 0.055, strength: -power.kick * part * power.neighbours / away.squareRoot()) }
        }
        barKick = Kick(time: 0, strength: power.bar * part)
        guard isLast else { return }
        glow = power.glow > 0 ? 1 : 0
        wash = power.wash > 0 ? 1 : 0
        plusKick = Kick(time: -0.12, strength: -power.plus)
        rings = power.rings.enumerated().map { Ring(radius: $1, colour: stage == .dawnCrystal ? crystal.lights[1] : glowing, time: -Double($0) * 0.09) }
        if stage == .dawnCrystal { wave = 0 }
    }

    /// 0 for the first stage, 6 for the last.
    private var rank: Double { Double(Stage.allCases.firstIndex(of: stage) ?? 0) }
    private mutating func colour() -> RGB {
        guard stage == .dawnCrystal else { return dice.roll() < 0.7 ? glowing : stage.shine }
        return crystal.lights[min(4, Int(dice.roll() * 5))]
    }

    private mutating func spray(at spot: Spot, _ count: Int) {
        for _ in 0..<count {
            let angle = -Double.pi / 2 + dice.roll(-1.15, 1.15), speed = dice.roll(50, power.fast)
            bits.append(Bit(x: spot.x, y: spot.y, speedX: cos(angle) * speed, speedY: sin(angle) * speed,
                            life: dice.roll(0.3, 0.5 + rank * 0.07), size: dice.roll(1.2, 2 + rank * 0.35), colour: colour(), angle: dice.roll() * turn))
        }
    }

    private func place(_ flight: Flight) -> Spot {
        let part = (flight.time - Self.gather) / flight.hop
        if part <= 0 { return Spot(places.tabs[flight.from], 0) }
        if part >= Double(flight.hops) { return Spot(places.tabs[flight.to], 0) }
        let hop = Int(part), along = part - Double(hop), a = places.tabs[flight.from + Int(flight.side) * hop], b = places.tabs[flight.from + Int(flight.side) * (hop + 1)]
        return Spot(mix(a, b, mix(along, easeBoth(along), 0.45)), -flight.height * 4 * along * (1 - along))
    }

    // MARK: Showing

    /// The new tab gets its colour when the comet is there.
    public var hasArrived: Bool { flight.map { $0.time >= $0.end } ?? true }

    public var highlight: Highlight {
        var shown = Highlight(x: places.tabs.indices.contains(tab) ? places.tabs[tab] : 0, width: places.tabWidth, height: 50, opacity: 1,
                              glow: 22 * glow * power.glow + (stage >= .crystal ? 4 * (rank - 4) : 0), light: max(glow * min(1, power.glow), stage >= .crystal ? 0.5 : 0))
        guard let flight else { return shown }
        if flight.time < Self.gather {
            let part = easeBoth(flight.time / Self.gather)
            shown.x = places.tabs[flight.from]
            (shown.width, shown.height) = (mix(places.tabWidth, 26, part), mix(50, 26, part))
            shown.opacity = 1 - part * 0.6
        } else if flight.time < flight.end {
            shown.opacity = 0
        } else {
            // Opens with a little too much, and settles.
            let time = (flight.time - flight.end) / Self.open, part = 1 - exp(-7.5 * time) * cos(13 * time)
            (shown.width, shown.height) = (mix(26, places.tabWidth, part), mix(26, 50, min(1.04, part)))
            shown.opacity = limit((flight.time - flight.end) / 0.08)
        }
        return shown
    }

    /// Where the shine is on the highlight, from 0 to 1.
    public var shinePlace: Double? { sweep.map { $0 / 0.9 } }
    public func lift(of tab: Int) -> Double { tabKicks.indices.contains(tab) ? tabKicks[tab].lift : 0 }
    public var barLift: Double { barKick.lift }
    public var plusLift: Double { plusKick.lift }

    /// What lies under the bar: light, and rings that spread.
    public var behind: [Mark] {
        let x = places.tabs.indices.contains(tab) ? places.tabs[tab] : 0
        var marks: [Mark] = []
        if wash > 0 {
            let light = power.wash * wash * wash
            marks.append(.light(glowing, at: Spot(x, -6), radius: 70 + rank * 17, opacity: light, adds: false))
            if stage == .dawnCrystal {
                marks += [.light(crystal.lights[2], at: Spot(x + 60, 0), radius: 130, opacity: light * 0.6, adds: false), .light(crystal.lights[4], at: Spot(x - 60, 0), radius: 130, opacity: light * 0.45, adds: false),
                          .light(RGB(0xFFE2A6), at: Spot(x, -10), radius: 110, opacity: light, adds: false)]
            }
        }
        for ring in rings where ring.time > 0 {
            let part = ring.time / 0.6
            marks.append(.ring(ring.colour, at: Spot(x, 0), across: mix(34, ring.radius + 22, easeOut(part)), up: mix(22, ring.radius, easeOut(part)), width: mix(5, 0.6, part),
                               opacity: pow(1 - part, 1.4) * (stage == .dawnCrystal ? 0.62 : 0.8)))
        }
        if let (away, strength) = waveNow {
            for side in [-1.0, 1.0] {
                for (index, colour) in crystal.lights.enumerated() {
                    marks.append(.light(colour, at: Spot(x + side * (away - Double(index) * 24), -4), radius: 74 - Double(index) * 4, opacity: strength * 0.5, adds: false))
                }
            }
        }
        return marks
    }

    private var waveNow: (away: Double, strength: Double)? {
        wave.map { time in
            let part = time / 0.95
            return (mix(0, 330, easeOut(part) * 0.55 + part * 0.45), pow(1 - part, 1.1) * limit(part * 8))
        }
    }

    /// Dawn light that rolls over the bar and the plus, to both sides. The colours go from `from` to `to`.
    public struct Band: Sendable {
        public let from: Double, to: Double
        public let colours: [(place: Double, colour: RGB, opacity: Double)]
    }
    public var bands: [Band] {
        guard let (away, strength) = waveNow, places.tabs.indices.contains(tab) else { return [] }
        let looks: [(Double, RGB, Double)] = [(0, crystal.lights[4], 0), (0.22, crystal.lights[3], 0.18), (0.45, crystal.lights[2], 0.34), (0.66, crystal.lights[1], 0.5), (0.84, crystal.lights[0], 0.55), (1, RGB(0xFFF6DF), 0)]
        return [-1.0, 1.0].map { side in
            let front = places.tabs[tab] + side * away
            return Band(from: front - side * 110, to: front + side * 34, colours: looks.map { (place: $0.0, colour: $0.1, opacity: $0.2 * strength) })
        }
    }

    /// What flies above the bar.
    public var front: [Mark] {
        var marks: [Mark] = []
        func hue(_ left: Double) -> RGB { stage == .dawnCrystal ? crystal.lights[min(4, max(0, Int((1 - left) * 5)))] : glowing }
        for strand in stage == .brightComet ? [-1.0, 1.0] : [0] {
            let puffs = trail.map { puff in (left: 1 - (clock - puff.born) / power.trail, spot: Spot(puff.x, puff.y + strand * sin(puff.born * 38) * 7)) }
            let thin = strand == 0 ? 1 : 0.75
            if stage > .stardust { marks += puffs.map { .light(hue($0.left), at: $0.spot, radius: power.width * 2.1 * $0.left + 3, opacity: (0.08 + rank * 0.028) * $0.left, adds: false) } }
            marks += puffs.map { .disc(hue($0.left), at: $0.spot, radius: power.width * thin * $0.left, opacity: 0.5 * $0.left * $0.left) }
            marks += puffs.map { .disc(stage >= .crystal ? .white : stage.shine, at: $0.spot, radius: power.width * 0.48 * thin * $0.left, opacity: 0.55 * $0.left * $0.left) }
        }
        for bit in bits {
            let left = 1 - bit.age / bit.life
            marks.append(stage >= .brightComet && bit.size > 1.8 ? .star(bit.colour, at: Spot(bit.x, bit.y), radius: bit.size * 1.9, turn: bit.angle * 0.3, bend: 0, opacity: left)
                         : .disc(bit.colour, at: Spot(bit.x, bit.y), radius: bit.size * left + 0.4, opacity: left))
        }
        if let flight, flight.time >= Self.gather, flight.time < flight.end { marks += Self.body(stage, at: place(flight), size: power.size, time: flight.time * 9, crystal: crystal) }
        return marks
    }

    /// The comet, small and in colours that also show on white.
    static func body(_ stage: Stage, at spot: Spot, size: Double, time: Double, crystal: Crystal) -> [Mark] {
        let rank = Double(Stage.allCases.firstIndex(of: stage) ?? 0)
        var marks: [Mark] = []
        if stage > .stardust { marks.append(.light(stage == .dawnCrystal ? crystal.glow : stage.glow, at: spot, radius: (24 + rank * 3) * size, opacity: 0.3 + rank * 0.07, adds: false)) }
        if stage >= .crystal { marks.append(.light(.white, at: spot, radius: 26 * size, opacity: 0.8, adds: false)) }
        func gem(_ look: Solid.Look, lean: Double = 0.2, tilt: Double, spin: Double, edge: Double) -> [Mark] {
            Solid.gem.marks(at: spot, size: 19 * size, turned: time * spin, leaning: lean, tilted: tilt, look, edge: edge)
        }
        switch stage {
        case .stardust: marks += Solid.rock.marks(at: spot, size: 13 * size, turned: time * 0.8, leaning: 0.4 + time * 0.5, tilted: 0, .stone)
        case .meteor: marks += Solid.rock.marks(at: spot, size: 13 * size, turned: time * 1.6, leaning: time, tilted: 0, .hot)
        case .comet: marks += [.disc(RGB(0xFFB54F), at: spot, radius: 12 * size, opacity: 1), .light(RGB(0xFFFBEE), at: Spot(spot.x - 1.5 * size, spot.y - 1.5 * size), radius: 14 * size, opacity: 1, adds: false)]
        case .brightComet:
            marks += [.disc(RGB(0x4F8DFF), at: spot, radius: 13 * size, opacity: 1), .light(.white, at: spot, radius: 13 * size, opacity: 0.9, adds: false),
                      .star(.white, at: spot, radius: 12.5 * size, turn: 0, bend: 0.16, opacity: 1)]
        case .starShard: marks += gem(.lilac, lean: 0.25, tilt: 0.82, spin: 1.4, edge: 0.5)
        case .crystal: marks += gem(.ice, tilt: 0.25, spin: 1.2, edge: 0.6)
        case .dawnCrystal:
            for index in 0..<8 {
                marks.append(.ray(at: spot, angle: Double(index + 1) * turn / 8, length: (25 + Double(index % 2) * 6) * size, width: 3.2 * size, opacity: 0.55))
            }
            marks += gem(crystal.look, tilt: 0.2, spin: 1.2, edge: 0.7)
            for index in 0..<3 {
                let angle = time * 1.7 + Double(index) * turn / 3
                marks += Solid.gem.marks(at: Spot(spot.x + cos(angle) * 31 * size, spot.y + sin(angle) * 13 * size), size: 6.5 * size, turned: time * 3 + Double(index), leaning: 0.2, tilted: 0.2,
                                         index % 2 == 1 ? .ice : crystal.look, edge: 0.5)
            }
        }
        return marks
    }
}
