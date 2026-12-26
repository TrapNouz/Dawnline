import SwiftUI
import DawnlineCore

/// Draws the corners of any style.
struct CornerShape: InsettableShape {
    var corners: Corners
    private var inset = 0.0

    init(_ corners: Corners) { self.corners = corners }

    func inset(by amount: CGFloat) -> CornerShape {
        var smaller = self
        smaller.inset += Double(amount)
        return smaller
    }

    /// How far they reach changes step by step. How they bend changes at once.
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(corners.topLeading, corners.topTrailing), AnimatablePair(corners.bottomTrailing, corners.bottomLeading)) }
        set {
            corners.topLeading = newValue.first.first
            corners.topTrailing = newValue.first.second
            corners.bottomTrailing = newValue.second.first
            corners.bottomLeading = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: CGFloat(inset), dy: CGFloat(inset))
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let fitted = corners.fitted(width: Double(rect.width), height: Double(rect.height), inset: inset)
        let topLeading = CGFloat(fitted.topLeading), topTrailing = CGFloat(fitted.topTrailing)
        let bottomTrailing = CGFloat(fitted.bottomTrailing), bottomLeading = CGFloat(fitted.bottomLeading)
        guard corners.bend == .cut else {
            return UnevenRoundedRectangle(topLeadingRadius: topLeading, bottomLeadingRadius: bottomLeading, bottomTrailingRadius: bottomTrailing, topTrailingRadius: topTrailing,
                                          style: corners.bend == .smooth ? .continuous : .circular).path(in: rect)
        }
        return Path { path in
            path.move(to: CGPoint(x: rect.minX + topLeading, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - topTrailing, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + topTrailing))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - bottomTrailing))
            path.addLine(to: CGPoint(x: rect.maxX - bottomTrailing, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + bottomLeading, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - bottomLeading))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + topLeading))
            path.closeSubpath()
        }
    }
}

extension EnvironmentValues {
    /// The style someone chose. Every card and button follows it.
    @Entry var corners = CornerStyle.smooth
}

/// Rows that belong together: all on one card, or each on its own. The chosen corners decide that.
struct Rows<Content: View>: View {
    @Environment(\.corners) private var corners
    @Environment(\.cardGround) private var ground
    var fill = Palette.tile
    /// Something flies here to be the first row. The card behind the rows then waits until it is there, or it would lie there empty.
    var awaitsFirst = false
    @ViewBuilder let content: Content
    @State private var isThere = false

    var body: some View {
        let isInk = Appearance.shared.isInk
        VStack(spacing: corners.gap) { content }
            // One card behind them, so that no hole opens up while a row comes or goes.
            .background { if corners.joinsRows { CornerShape(corners.card()).fill(Palette.card(fill, on: ground)).overlay { if isInk { CornerShape(corners.card()).strokeBorder(Palette.hairline, lineWidth: 1) } }.opacity(isThere || !awaitsFirst ? 1 : 0) } }
            .onAppear { if awaitsFirst { withAnimation(.smooth(duration: 0.2).delay(0.4)) { isThere = true } } else { isThere = true } }
    }
}

extension View {
    /// One row of `Rows`, or a card that stands alone. `line` is where the line below it begins, when all of them lie on one card.
    /// `isInside` is for a row on a card that holds more. It can't be told from that card until it is lifted off.
    func tile(_ index: Int = 0, of count: Int = 1, isDone: Bool = false, isInside: Bool = false, isLifted: Bool = false, fill: Color = Palette.tile, line: CGFloat = 18) -> some View {
        modifier(Tile(index: index, count: count, isDone: isDone, isInside: isInside, isLifted: isLifted, fill: fill, line: line))
    }

    /// One card for all that belongs together, whatever the chosen corners do with single rows.
    func onOneCard() -> some View { modifier(OneCard()) }

    /// A card in Ink is barely lighter than the page, so a thin rim shows where it ends.
    func inkOutline() -> some View { modifier(InkOutline()) }

    /// Puts it on a card of its own, as wide as it is.
    func onCard(_ fill: Color = Palette.card) -> some View { modifier(OnCard(fill: fill)) }
}

private struct Tile: ViewModifier {
    @Environment(\.corners) private var corners
    @Environment(\.cardGround) private var ground
    let index: Int
    let count: Int
    let isDone: Bool
    let isInside: Bool
    let isLifted: Bool
    let fill: Color
    let line: CGFloat

    func body(content: Content) -> some View {
        let isInk = Appearance.shared.isInk
        // Between tight corners, a ticked row stands out by rounding off on its own.
        let isAlone = isDone && corners == .stacked
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card(isInside && isLifted ? Palette.quiet : fill, on: ground), in: CornerShape(isInside || isAlone ? corners.card(isInside: isInside) : corners.card(index, of: count)))
            // The lines of that look have cards that are barely lighter than the page, so each has a rim.
            .overlay { if isInk, !corners.joinsRows, !isInside { CornerShape(isAlone ? corners.card() : corners.card(index, of: count)).strokeBorder(Palette.hairline, lineWidth: 1).allowsHitTesting(false).accessibilityHidden(true) } }
            .overlay(alignment: .bottom) {
                if corners.joinsRows || isInside, index < count - 1 {
                    Palette.hairline.frame(height: 1).padding(.leading, line).padding(.trailing, isInside || isInk ? 12 : 0).accessibilityHidden(true)
                }
            }
    }
}

private struct OneCard: ViewModifier {
    @Environment(\.corners) private var corners
    @Environment(\.cardGround) private var ground

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card(Palette.tile, on: ground))
            .clipShape(CornerShape(corners.card()))
            .inkOutline()
    }
}

private struct OnCard: ViewModifier {
    @Environment(\.corners) private var corners
    @Environment(\.cardGround) private var ground
    let fill: Color

    func body(content: Content) -> some View { content.background(Palette.card(fill, on: ground), in: CornerShape(corners.card())).inkOutline() }
}

private struct InkOutline: ViewModifier {
    @Environment(\.corners) private var corners

    func body(content: Content) -> some View {
        content.overlay { if Appearance.shared.isInk { CornerShape(corners.card()).strokeBorder(Palette.hairline, lineWidth: 1).allowsHitTesting(false).accessibilityHidden(true) } }
    }
}
