import Foundation

/// What the microphone heard in the last second or two.
public struct Sounds: Equatable, Sendable {
    /// How sure iOS is of each name it knows, from 0 to 1.
    public var names: [String: Double]
    /// In decibels. 0 is the loudest there is.
    public var loudness: Double

    public init(names: [String: Double], loudness: Double) { (self.names, self.loudness) = (names, loudness) }
    var hasMusic: Bool { names["music", default: 0] >= 0.5 }
}

/// What gives away that someone is doing a task: the sound it makes.
/// Only sounds that iOS really knows. The levels come from 2000 public recordings of everyday sounds, see `docs/design.md`.
public enum SoundSign: String, CaseIterable, Sendable {
    case water, teeth, vacuum

    /// By the icon of the task, so that it works in every language. Nil for one that can't be heard.
    public static func of(_ symbol: String) -> SoundSign? {
        switch symbol {
        case "shower.fill", "shower.handheld.fill", "shower.sidejet.fill", "bathtub.fill", "sink.fill", "dishwasher.fill": .water
        case "mouth.fill": .teeth
        case "robotic.vacuum.fill": .vacuum
        default: nil
        }
    }

    /// As in "it can hear the water".
    var name: String {
        switch self {
        case .water: "the water"
        case .teeth: "your toothbrush"
        case .vacuum: "the vacuum"
        }
    }

    /// The names iOS has for it. A shower sounds like rain to it, a full tap like a waterfall.
    private var names: [String] {
        switch self {
        case .water: ["water", "water_tap_faucet", "bathtub_filling_washing", "sink_filling_washing", "rain", "raindrop", "waterfall", "stream_burbling",
                      "liquid_spraying", "liquid_splashing", "liquid_pouring", "liquid_dripping", "liquid_filling_container", "liquid_trickle_dribble"]
        case .teeth: ["toothbrush"]
        case .vacuum: ["vacuum_cleaner"]
        }
    }

    /// How sure iOS has to be. It hardly ever takes anything else in a home for a toothbrush or a vacuum cleaner, so a small guess is enough.
    /// Its guesses about water in a quiet room stay below 0.3.
    fileprivate var least: Double {
        switch self {
        case .water: 0.3
        case .teeth: 0.07
        case .vacuum: 0.05
        }
    }
    /// Music covers the water, but on its own it never sounds like it.
    fileprivate var leastWithMusic: Double { self == .water ? 0.12 : least }
    /// From here on it can't be a fan or the wind.
    fileprivate var certain: Double { self == .water ? 0.5 : least }

    fileprivate func level(in sounds: Sounds) -> Double { names.lazy.map { sounds.names[$0] ?? 0 }.max() ?? 0 }

    var pace: HandsFree.Pace {
        switch self {
        case .water, .vacuum: .init(least: 30, pause: 45, warning: 15)
        // It only takes two minutes in all.
        case .teeth: .init(least: 20, pause: 20, warning: 10)
        }
    }
}

/// Follows a task by its sound, and finds out when it is done. Plain values, so that a whole shower can be played in a test.
public struct HandsFree: Equatable, Sendable {
    public enum Stage: Hashable, Sendable {
        /// Its turn comes after this cooldown. Nothing counts yet.
        case waiting
        /// Nothing yet.
        case listening
        /// There it is.
        case hearing
        /// It stopped. That can be a pause: someone soaps up with the water off.
        case off
        /// It stayed quiet. At that time the task is done, unless the sound comes back.
        case ending(at: Date)
    }

    /// In seconds.
    public struct Pace: Equatable, Sendable {
        /// How long the sound has to go on in all before its end means anything. Washing hands is no shower.
        public var least: Double
        /// How long it can stop without a word.
        public var pause: Double
        /// How long someone can then still say no.
        public var warning: Double

        public init(least: Double, pause: Double, warning: Double) { (self.least, self.pause, self.warning) = (least, pause, warning) }
    }

    public let task: UUID
    public let sign: SoundSign
    public private(set) var stage: Stage
    /// How long it was heard in all.
    public private(set) var heard = 0.0
    /// How loud it was while there was no doubt.
    private var usual: Double?
    /// A fan that runs on after the shower is at least this much softer.
    private static let softer = 10.0
    /// Reports come about once a second. After more than this, in seconds, nobody was listening.
    private static let longestGap = 5.0
    private var pace: Pace
    private var silence = 0.0
    private var recent: [Bool] = []
    private var last: Date?

    /// Nil when the task is not hands-free, or can't be heard.
    public init?(_ task: RoutineTask, isNow: Bool = true, pace: Pace? = nil) {
        guard let sign = task.soundSign else { return nil }
        self.init(sign: sign, for: task.id, isNow: isNow, pace: pace)
    }

    init(sign: SoundSign, for task: UUID = UUID(), isNow: Bool = true, pace: Pace? = nil) {
        self.task = task
        self.sign = sign
        self.pace = pace ?? sign.pace
        stage = isNow ? .listening : .waiting
    }

    /// The cooldown before it is over.
    public mutating func begin() {
        if stage == .waiting { stage = .listening }
    }

    private mutating func isThere(in sounds: Sounds) -> Bool {
        let level = sign.level(in: sounds)
        if sounds.hasMusic { return level >= sign.leastWithMusic }
        if level >= sign.certain {
            usual = usual.map { $0 + (sounds.loudness - $0) * 0.1 } ?? sounds.loudness
            return true
        }
        return level >= sign.least && usual.map { sounds.loudness > $0 - Self.softer } ?? true
    }

    /// Takes in what was heard a moment ago, about once a second. Returns true when the task is done.
    public mutating func hear(_ sounds: Sounds, at now: Date) -> Bool {
        // During a phone call nothing is heard. That is no sound and no silence.
        let gap = last.map { max(0, now.timeIntervalSince($0)) } ?? 0, passed = min(2, gap)
        if gap > Self.longestGap { goOn() }
        last = now
        guard stage != .waiting else { return false }
        // A single slip of the ear changes nothing.
        recent = (recent + [isThere(in: sounds)]).suffix(4)
        if recent.filter({ $0 }).count >= 2 {
            heard += passed
            silence = 0
            stage = .hearing
            return false
        }
        guard heard >= pace.least else {
            if recent.count == 4 { stage = .listening }
            return false
        }
        silence += passed
        let left = pace.pause + pace.warning - silence
        guard left > 0 else { return true }
        // The time to say no is named once, and then stays as it is.
        if left > pace.warning { stage = .off } else if case .ending = stage {} else { stage = .ending(at: now.addingTimeInterval(left)) }
        return false
    }

    /// After a pause of the routine, or a phone call. Whoever comes back is not done yet, however quiet it was before.
    public mutating func goOn() {
        silence = 0
        if case .ending = stage { stage = .off }
    }

    /// Someone says that they are not done. It waits twice as long from now on.
    public mutating func notYet() {
        silence = 0
        pace.pause *= 2
        stage = .off
    }
}

extension RoutineTask {
    /// What gives this task away. Nil when it is not hands-free, or can't be heard.
    public var soundSign: SoundSign? { isHandsFree ? SoundSign.of(symbol) : nil }
}

extension RoutineRun {
    /// What the microphone has to be open for, also during a pause: a hands-free task, or one that comes right after this cooldown.
    /// iOS opens the microphone only for an app that is on the screen. Someone who locks their iPhone in the cooldown would never be heard without that.
    public var toHear: (task: RoutineTask, isNow: Bool)? {
        guard !isOver else { return nil }
        // One whose time ran out can still be heard out, until the next one starts.
        if !isResting || timeUp != nil, current.soundSign != nil { return (current, true) }
        guard isResting, let next, next.soundSign != nil else { return nil }
        return (next, false)
    }
}

extension AppData {
    /// What to say when a task ended by itself. Nobody may be looking: the phone lies beside the shower.
    public func heardNotice(for id: UUID, at now: Date) -> PlannedNotification? {
        guard let run, run.finished.contains(id), let task = run.tasks.first(where: { $0.id == id }) else { return nil }
        let next = if run.isOver { "That was the last task." } else if let next = run.next, run.isResting {
            "\(next.name) starts in \(RunSettings.text(Int(run.remaining(at: now).rounded(.up))))."
        } else { "\(run.current.name) has started." }
        return .init(id: NotificationPlan.runPrefix + "heard", title: "\(task.name) is done", body: next, trigger: .at(now))
    }
}
