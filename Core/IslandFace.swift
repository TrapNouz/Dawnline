import Foundation

/// The words, the clock and the buttons of an island, for the Lock Screen and for all sizes of the Dynamic Island.
public struct IslandFace: Equatable, Sendable {
    public enum Clock: Equatable, Sendable {
        case down(from: Date, to: Date), up(since: Date), still(String)
        /// How much of a day is done, 0 to 1.
        case part(Double, count: Int)
        case none
        /// Needs room for hours.
        public var isLong: Bool {
            switch self {
            case .down(let start, let end): end.timeIntervalSince(start) >= 3600
            case .up: true
            case .still(let text): text.count > 5
            case .part, .none: false
            }
        }
    }

    /// One for each task of a routine. They fill up by themselves, one after the other.
    public enum Piece: Hashable, Sendable { case full, filling(from: Date, to: Date), still(Double) }

    public var title: String
    public var detail: String
    public var symbol: String
    public var isWater = false
    public var clock: Clock
    public var pieces: [Piece] = []
    /// Once nobody can say for sure what is going on: everything that comes by the clock, with a ring that fills when it is its turn.
    public var rings: [Island.Step] = []
    /// The first one is the main one.
    public var buttons: [IslandButton] = []
    public var subject: UUID?
    /// "10 min", for the button that leaves the routine as it is.
    public var usual = ""
    /// Where a tap leads to, after "dawnline://".
    public var place = "routine"
    /// Without any colours.
    public var isInk = false

    /// `isOutdated` is true once its own time is over and the app could not say what came then.
    public init(_ island: Island, isOutdated: Bool = false) {
        let now = island.now
        isInk = island.isInk ?? false
        (title, detail, symbol, isWater, clock, subject) = (now.name, "", now.symbol, now.isWater, .down(from: now.start, to: now.end), island.subject)
        switch island.kind {
        case .task, .cooldown:
            buttons = island.kind == .cooldown ? [.next, .pause] : [.done, .pause]
            // It no longer says which task is on, so its buttons are for the one that is.
            if isOutdated { subject = nil }
            if isOutdated, !island.later.isEmpty {
                (title, detail, symbol, isWater) = ("Your routine", "until \(Self.time(island.end))", "sunrise.fill", false)
                clock = .down(from: now.end, to: island.end)
                rings = (island.kind == .cooldown ? [] : [now]) + island.later.prefix(Self.mostRings - (island.kind == .cooldown ? 0 : 1))
                buttons = [.done, .pause]
            } else if isOutdated {
                (title, detail, symbol, isWater, clock, buttons) = ("Your routine", "The time of the last task is up", "sunrise.fill", false, .none, [.done])
            } else {
                detail = island.later.first.map { island.kind == .cooldown ? "\($0.name) is next" : "then \($0.name)" } ?? "Your last task"
                pieces = Self.pieces(of: island)
            }
        case .paused:
            (title, detail, symbol, isWater, clock) = ("Paused", now.name, "pause.fill", false, .still(QuickTask.clock(island.remaining)))
            pieces = Self.pieces(of: island)
            buttons = [.resume]
        case .quick:
            detail = isOutdated ? "Time is up" : "until \(Self.time(now.end))"
            if isOutdated { clock = .still("0:00") } else { pieces = [.filling(from: now.start, to: now.end)] }
            rings = isOutdated ? Array(island.later.prefix(Self.mostRings)) : []
            buttons = [.done, .more]
            place = "quick"
        case .tracking(let seconds):
            usual = RunSettings.text(seconds)
            (detail, clock, buttons) = ("\(usual) in your routine", .up(since: now.start), [.done])
        case .tracked(let seconds):
            usual = RunSettings.text(seconds)
            (title, detail, symbol) = ("\(now.name) took", "\(usual) in your routine", "checkmark")
            (clock, buttons) = (.still(QuickTask.clock(now.end.timeIntervalSince(now.start).rounded(.down))), [.use, .keep])
        case .left(let count, let done):
            (title, detail) = (count == 1 ? "1 task left today" : "\(count) tasks left today", "Next: \(now.name)")
            (clock, place) = (.part(Double(done) / Double(max(1, done + count)), count: count), "todo")
            if isOutdated { (title, detail, clock, symbol) = ("A new day", "Open Dawnline to see its tasks", .none, "sunrise.fill") }
        case .finished(let done, let all):
            (title, detail, clock) = (done == all ? "Routine complete" : "Done for today", all == 1 ? "" : "\(done) of \(all) tasks", .none)
        }
    }

    static let mostRings = 6, mostBefore = 4

    private static func pieces(of island: Island) -> [Piece] {
        let coming = island.later.map { Piece.filling(from: $0.start, to: $0.end) }, before = Array(repeating: Piece.full, count: min(mostBefore, island.before))
        switch island.kind {
        case .cooldown: return before + coming
        // While it is paused, nothing may fill up by itself.
        case .paused:
            let all = island.now.end.timeIntervalSince(island.now.start), rest = Array(repeating: Piece.still(0), count: coming.count)
            return before + (island.now.isRest ? [] : [.still(all > 0 ? 1 - island.remaining / all : 0)]) + rest
        default: return before + [.filling(from: island.now.start, to: island.now.end)] + coming
        }
    }

    private static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}
