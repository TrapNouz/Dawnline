import Foundation

/// A row on its way into the bin: it folds up around its icon, swings over the bin and drops in.
public struct BinFlight: Equatable, Sendable {
    /// Seconds until it is in the bin, and until the lid has to open for it.
    public static let length = 0.93, lid = 0.28

    /// One moment of it. `x` and `y` are its middle.
    public struct Pose: Equatable, Sendable {
        public var x: Double, y: Double, width: Double, height: Double
        /// How much of the title is there.
        public var title: Double
        public var scale: Double, angle: Double, opacity: Double
    }

    /// The middle of the row, and how large it is.
    public var row: Spot, width: Double, height: Double
    public var bin: Spot

    public init(row: Spot, width: Double, height: Double, bin: Spot) {
        self.row = row
        self.width = width
        self.height = height
        self.bin = bin
    }

    public func pose(at time: Double) -> Pose {
        let top = min(row.y - 30, bin.y - 150)
        return Pose(x: Way([(0.16, row.x), (0.72, bin.x)]).at(time),
                    y: Way([(0, row.y), (0.16, row.y - 8), (0.48, top), (0.76, bin.y - 40), (Self.length, bin.y + 2)]).at(time),
                    width: Way([(0, width), (0.32, 60)]).at(time),
                    height: Way([(0, height), (0.32, 60)]).at(time),
                    title: min(1, max(0, 1 - time / 0.2)),
                    scale: Way([(0, 1), (0.14, 1.03), (0.48, 0.9), (0.76, 0.46), (Self.length, 0.2)]).at(time),
                    angle: Way([(0, 0), (0.3, -7), (0.76, 16), (Self.length, 24)]).at(time),
                    opacity: min(1, max(0, (Self.length - time) / 0.09)))
    }
}

/// A smooth way through some values, each at its own time. It starts and ends at rest.
struct Way {
    private let points: [(time: Double, value: Double)]

    init(_ points: [(Double, Double)]) { self.points = points.map { ($0.0, $0.1) } }

    func at(_ time: Double) -> Double {
        guard let first = points.first, let last = points.last else { return 0 }
        guard time > first.time else { return first.value }
        guard time < last.time, let next = points.firstIndex(where: { $0.time > time }) else { return last.value }
        /// As fast as from the point before to the one after, but never so fast that it goes past a point and has to come back.
        func speed(_ index: Int) -> Double {
            guard index > 0, index < points.count - 1 else { return 0 }
            func slope(_ from: Int, _ to: Int) -> Double { (points[to].value - points[from].value) / (points[to].time - points[from].time) }
            let before = slope(index - 1, index), after = slope(index, index + 1), mean = slope(index - 1, index + 1)
            guard before * after > 0 else { return 0 }
            return before > 0 ? min(mean, 3 * min(before, after)) : max(mean, 3 * max(before, after))
        }
        let from = points[next - 1], to = points[next], span = to.time - from.time, t = (time - from.time) / span, t2 = t * t, t3 = t2 * t
        return (2 * t3 - 3 * t2 + 1) * from.value + (t3 - 2 * t2 + t) * span * speed(next - 1) + (3 * t2 - 2 * t3) * to.value + (t3 - t2) * span * speed(next)
    }
}
