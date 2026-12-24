import Foundation

/// How someone changes a routine task.
public enum EditStyle: String, Codable, CaseIterable, Sendable {
    /// A card for each task, to slide through.
    case cards
    /// One plain page for the task that was tapped.
    case page
}

/// Rows while one of them is being slid to another place. The others make room for it.
public struct Sliding: Equatable, Sendable {
    /// The place it came from.
    public let from: Int
    /// How far it is from there now. A little more than the first or last place at most.
    public let moved: Double
    private let heights: [Double]
    private let gap: Double

    /// `heights` are those of all rows, in the order they had before.
    public init(from: Int, moved: Double, heights: [Double], gap: Double) {
        self.from = from
        self.heights = heights
        self.gap = gap
        let up = heights[..<from].reduce(0) { $0 + $1 + gap }, down = heights[(from + 1)...].reduce(0) { $0 + $1 + gap }
        self.moved = min(max(moved, -up - 12), down + 12)
    }

    /// The place it gets when it is let go: past every row whose middle it has crossed.
    public var target: Int {
        var place = from, crossed = 0.0
        if moved > 0 {
            for index in (from + 1)..<max(from + 1, heights.count) {
                guard moved > crossed + (heights[index] + gap) / 2 else { break }
                crossed += heights[index] + gap
                place = index
            }
        } else {
            for index in stride(from: from - 1, through: 0, by: -1) {
                guard -moved > crossed + (heights[index] + gap) / 2 else { break }
                crossed += heights[index] + gap
                place = index
            }
        }
        return place
    }

    /// Where a row stands now, counted from the top.
    public func place(of index: Int) -> Int {
        let target = target
        if index == from { return target }
        if index > from, index <= target { return index - 1 }
        if index < from, index >= target { return index + 1 }
        return index
    }

    /// How far a row is from where it was.
    public func offset(of index: Int) -> Double {
        if index == from { return moved }
        return Double(place(of: index) - index) * (heights[from] + gap)
    }

    /// The rows in their new order.
    public func order<Row>(of rows: [Row]) -> [Row] {
        var rows = rows
        let row = rows.remove(at: from)
        rows.insert(row, at: target)
        return rows
    }
}
