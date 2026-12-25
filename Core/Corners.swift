import Foundation

/// How cards, rows and buttons are shaped. Everyone picks the look they like.
public enum CornerStyle: String, Codable, CaseIterable, Sendable {
    /// Bends in slowly, like the widgets of an iPhone.
    case smooth
    /// Wide on the outside, tight between rows that lie close together.
    case stacked
    case round, crisp, leaf, cut

    /// Rows that belong together lie on one card, with a line between them. Otherwise each has a card of its own.
    public var joinsRows: Bool {
        switch self {
        case .smooth, .crisp, .cut: true
        case .stacked, .round, .leaf: false
        }
    }

    /// The room between two rows, in points.
    public var gap: Double {
        switch self {
        case .smooth, .crisp, .cut: 0
        case .stacked: 3
        case .round, .leaf: 6
        }
    }

    private var bend: Corners.Bend {
        switch self {
        case .smooth: .smooth
        case .stacked, .round, .crisp, .leaf: .round
        case .cut: .cut
        }
    }

    /// A card, or one of the rows that belong together. `isInside` is for rows that lie on a card themselves.
    public func card(_ index: Int = 0, of count: Int = 1, isInside: Bool = false) -> Corners {
        switch self {
        case .smooth: ends(isInside ? 13 : 20, 0, index, count)
        case .crisp: ends(isInside ? 5 : 8, 0, index, count)
        case .cut: ends(isInside ? 9 : 14, 0, index, count)
        case .stacked: ends(isInside ? 18 : 26, isInside ? 6 : 8, index, count)
        case .round: Corners(all: isInside ? 23 : 30, bend: bend)
        case .leaf: Corners(wide: isInside ? 19 : 26, narrow: isInside ? 5 : 7, bend: bend)
        }
    }

    /// A button. It gives a little while it is pressed.
    public func button(height: Double, isPressed: Bool = false) -> Corners {
        switch self {
        case .smooth: Corners(all: height * (isPressed ? 0.25 : 0.33), bend: bend)
        case .crisp: Corners(all: min(10, height * 0.16) * (isPressed ? 0.5 : 1), bend: bend)
        case .cut: Corners(all: height * (isPressed ? 0.15 : 0.24), bend: bend)
        case .stacked: Corners(all: height * (isPressed ? 0.28 : 0.5), bend: bend)
        case .round: Corners(all: height * (isPressed ? 0.4 : 0.5), bend: bend)
        case .leaf: Corners(wide: height * (isPressed ? 0.36 : 0.5), narrow: height * (isPressed ? 0.24 : 0.12), bend: bend)
        }
    }

    /// One of two buttons that belong together, such as minus and plus.
    public func half(isFirst: Bool, height: Double) -> Corners {
        var new = button(height: height)
        let inner = self == .round ? new.topTrailing : min(8, height * 0.14)
        if isFirst { (new.topTrailing, new.bottomTrailing) = (inner, inner) } else { (new.topLeading, new.bottomLeading) = (inner, inner) }
        return new
    }

    /// Something about as wide as it is high, such as the add button.
    public func square(_ side: Double) -> Corners {
        switch self {
        case .smooth, .stacked: Corners(all: side * 0.31, bend: bend)
        case .round: Corners(all: side * 0.5, bend: bend)
        case .crisp: Corners(all: side * 0.14, bend: bend)
        case .cut: Corners(all: side * 0.24, bend: bend)
        case .leaf: Corners(wide: side * 0.5, narrow: side * 0.14, bend: bend)
        }
    }

    /// The same, but never a circle: for what has to look like a box, such as the ticks of a list.
    public func box(_ side: Double) -> Corners { self == .round ? Corners(all: side * 0.32, bend: bend) : square(side) }

    /// Only the ends of a group are wide.
    private func ends(_ wide: Double, _ narrow: Double, _ index: Int, _ count: Int) -> Corners {
        let top = index == 0 ? wide : narrow, bottom = index == count - 1 ? wide : narrow
        return Corners(topLeading: top, topTrailing: top, bottomTrailing: bottom, bottomLeading: bottom, bend: bend)
    }
}

/// The corners of one shape: how far each of them reaches, in points, and how they bend.
public struct Corners: Equatable, Sendable {
    public enum Bend: Sendable { case smooth, round, cut }

    public var topLeading: Double
    public var topTrailing: Double
    public var bottomTrailing: Double
    public var bottomLeading: Double
    public var bend: Bend

    public init(topLeading: Double, topTrailing: Double, bottomTrailing: Double, bottomLeading: Double, bend: Bend) {
        self.topLeading = topLeading
        self.topTrailing = topTrailing
        self.bottomTrailing = bottomTrailing
        self.bottomLeading = bottomLeading
        self.bend = bend
    }

    public init(all reach: Double, bend: Bend) { self.init(topLeading: reach, topTrailing: reach, bottomTrailing: reach, bottomLeading: reach, bend: bend) }
    /// Two opposite corners are wide, like a leaf.
    init(wide: Double, narrow: Double, bend: Bend) { self.init(topLeading: wide, topTrailing: narrow, bottomTrailing: wide, bottomLeading: narrow, bend: bend) }

    /// What fits into this size, when the shape is drawn a little smaller on every side. Corners that would meet shrink together.
    public func fitted(width: Double, height: Double, inset: Double = 0) -> Corners {
        var new = Corners(topLeading: max(0, topLeading - inset), topTrailing: max(0, topTrailing - inset),
                          bottomTrailing: max(0, bottomTrailing - inset), bottomLeading: max(0, bottomLeading - inset), bend: bend)
        let across = max(new.topLeading + new.topTrailing, new.bottomLeading + new.bottomTrailing)
        let down = max(new.topLeading + new.bottomLeading, new.topTrailing + new.bottomTrailing)
        let part = min(1, across > 0 ? max(0, width) / across : 1, down > 0 ? max(0, height) / down : 1)
        new.topLeading *= part
        new.topTrailing *= part
        new.bottomTrailing *= part
        new.bottomLeading *= part
        return new
    }

    /// The same corners in a smaller or larger picture.
    public func scaled(_ part: Double) -> Corners {
        Corners(topLeading: topLeading * part, topTrailing: topTrailing * part, bottomTrailing: bottomTrailing * part, bottomLeading: bottomLeading * part, bend: bend)
    }

    /// The corners of a frame that runs around this shape, that far outside of it.
    public func around(_ distance: Double) -> Corners {
        // A cut corner that is moved out by the same distance on all three sides grows less than a round one.
        let more = bend == .cut ? distance * 0.586 : distance
        return Corners(topLeading: topLeading + more, topTrailing: topTrailing + more, bottomTrailing: bottomTrailing + more, bottomLeading: bottomLeading + more, bend: bend)
    }

    /// How round a shape behind this one has to be, so that it shows at no corner. A cut takes more away than a bend that reaches as far.
    public var radiusBehind: Double { max(topLeading, topTrailing, bottomTrailing, bottomLeading) * (bend == .cut ? 1.71 : 1) }

    /// How round it is on the whole.
    var average: Double { (topLeading + topTrailing + bottomTrailing + bottomLeading) / 4 }
}
