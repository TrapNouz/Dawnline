// Just enough of SwiftUI to check the types of some app files on Linux. Nothing here runs.
@_exported import Foundation
@_exported import Observation

@MainActor @preconcurrency public protocol View { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency var body: Body { get } }
extension Never: View { public var body: Never { fatalError() } }
public struct EmptyView: View { public init() {}; public var body: Never { fatalError() } }
public struct Many<each T: View>: View { init() {}; public var body: Never { fatalError() } }
public struct Either<A: View, B: View>: View { public var body: Never { fatalError() } }
extension Optional: View where Wrapped: View { public var body: Never { fatalError() } }
public struct AnyV: View { public init() {}; public var body: Never { fatalError() } }
public struct AnyView: View { public init<V: View>(_ v: V) {}; public var body: Never { fatalError() } }
@resultBuilder public enum ViewBuilder {
    public static func buildExpression<C: View>(_ c: C) -> C { c }
    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<C: View>(_ c: C) -> C { c }
    public static func buildBlock<each C: View>(_ c: repeat each C) -> Many<repeat each C> { fatalError() }
    public static func buildIf<C: View>(_ c: C?) -> C? { c }
    public static func buildEither<A: View, B: View>(first: A) -> Either<A, B> { fatalError() }
    public static func buildEither<A: View, B: View>(second: B) -> Either<A, B> { fatalError() }
}

// MARK: Values
public struct LocalizedStringKey: ExpressibleByStringInterpolation, Equatable { public init(stringLiteral v: String) {}; public init(_ s: String) {} }
public struct Angle { public static func degrees(_ d: Double) -> Angle { fatalError() }; public static func radians(_ d: Double) -> Angle { fatalError() } }
public struct UnitPoint: Sendable { public init(x: CGFloat, y: CGFloat) {}; public static let top = Self(x: 0, y: 0), bottom = top, leading = top, trailing = top, center = top }
public enum ColorScheme { case light, dark }
public struct Alignment { public static let top = Self(), bottom = Self(), leading = Self(), trailing = Self(), center = Self(), topLeading = Self(), bottomTrailing = Self(), bottomLeading = Self() }
public enum HorizontalAlignment { case leading, center, trailing }
public enum VerticalAlignment { case top, center, bottom, firstTextBaseline }
public struct Edge { public struct Set: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let horizontal = Self(rawValue: 1), vertical = Self(rawValue: 2), top = Self(rawValue: 4), bottom = Self(rawValue: 8), leading = Self(rawValue: 16), trailing = Self(rawValue: 32), all = Self(rawValue: 63) } }
public struct Animation: Sendable {
    public static let smooth = Self(); public static func smooth(duration: Double = 0.5, extraBounce: Double = 0) -> Self { Self() }
    public static func spring(duration: Double = 0.5, bounce: Double = 0) -> Self { Self() }; public static func easeInOut(duration: Double) -> Self { Self() }; public static func snappy(duration: Double) -> Self { Self() }
}
public struct Transaction { public var animation: Animation? }
@discardableResult public func withAnimation<R>(_ a: Animation? = nil, _ body: () throws -> R) rethrows -> R { try body() }
public struct SensoryFeedback { public static let success = Self(), selection = Self(), warning = Self() }
public struct AnyTransition {
    public static let opacity = Self(), identity = Self(); public static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> Self { Self() }; public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> Self { Self() }
    public static func asymmetric(insertion: Self, removal: Self) -> Self { Self() }; public func combined(with: Self) -> Self { self }
    public init() {}
}
public struct ContentTransition { public static let opacity = Self(); public static func numericText(countsDown: Bool = false) -> Self { Self() } }
public struct Font { public enum Weight { case thin, ultraLight, regular, medium, semibold, bold }; public static let largeTitle = Self(), title3 = Self(), body = Self(), subheadline = Self(), headline = Self(), caption2 = Self(), footnote = Self()
    public func weight(_ w: Weight) -> Self { self }; public static func system(size: CGFloat, weight: Weight? = nil) -> Self { Self() } }
public enum TextAlignment { case leading, center, trailing }
public enum RoundedCornerStyle { case circular, continuous }
public enum CGLineCap { case butt, round, square }
public enum CGLineJoin { case miter, round, bevel }
public struct StrokeStyle { public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {} }
public enum DynamicTypeSize: Comparable { case large, xLarge, accessibility1 }
public struct AccessibilityTraits: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let isHeader = Self(rawValue: 1), isSelected = Self(rawValue: 2), isModal = Self(rawValue: 4), isButton = Self(rawValue: 8) }
public enum AccessibilityChildBehavior { case combine, contain, ignore }
public enum AccessibilityNotification { public struct Announcement { public init(_ s: String) {}; public func post() {} } }
public struct SafeAreaRegions { }

// MARK: Styles and shapes
public protocol ShapeStyle: Sendable {}
public struct AnyShapeStyle: ShapeStyle { public init<S: ShapeStyle>(_ s: S) {} }
public struct Color: ShapeStyle, View, Hashable { public enum RGBColorSpace { case sRGB }; nonisolated public init(_ s: RGBColorSpace, red: Double, green: Double, blue: Double, opacity: Double = 1) {}; nonisolated public init(_ name: String) {}
    nonisolated public func opacity(_ o: Double) -> Color { self }; nonisolated public static let clear = Color(""), white = Color(""), black = Color(""); public var body: Never { fatalError() } }
extension ShapeStyle where Self == Color { public static var white: Color { .init("") }; public static var black: Color { .init("") }; public static var clear: Color { .init("") } }
public struct Gradient: ShapeStyle { public struct Stop { public init(color: Color, location: CGFloat) {} }; public init(colors: [Color]) {}; public init(stops: [Stop]) {} }
public struct LinearGradient: ShapeStyle, View { public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {}; public var body: Never { fatalError() } }
public struct Path: Sendable { public func trimmedPath(from: CGFloat, to: CGFloat) -> Path { self }; public init() {}; public init(_ r: CGRect) {}; public init(_ f: (inout Path) -> Void) {}; public init(ellipseIn: CGRect) {}; public init(roundedRect: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}
    public mutating func move(to: CGPoint) {}; public mutating func addLine(to: CGPoint) {}; public mutating func addLines(_ l: [CGPoint]) {}; public mutating func closeSubpath() {}; public mutating func addEllipse(in: CGRect) {}
    public mutating func addQuadCurve(to: CGPoint, control: CGPoint) {}; public mutating func addRoundedRect(in: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {} }
extension Path: Shape { nonisolated public func path(in rect: CGRect) -> Path { self } }
public protocol Shape: View, Sendable { nonisolated func path(in rect: CGRect) -> Path }
extension Shape { public var body: AnyV { AnyV() }
    public func fill<S: ShapeStyle>(_ s: S) -> some View { AnyV() }; public func stroke(style: StrokeStyle) -> some Shape { Path() }; public func stroke<S: ShapeStyle>(_ s: S, style: StrokeStyle) -> some View { AnyV() }; public func stroke<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1) -> some View { AnyV() }
    public func strokeBorder<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1) -> some View { AnyV() }
    public func strokeBorder<S: ShapeStyle>(_ s: S, style: StrokeStyle, antialiased: Bool = true) -> some View { AnyV() } }
public struct Capsule: Sendable { public init() {} }
extension Capsule: Shape { nonisolated public func path(in rect: CGRect) -> Path { Path() } }
public struct Circle: Sendable { public init() {} }
extension Circle: InsettableShape { nonisolated public func path(in rect: CGRect) -> Path { Path() }; nonisolated public func inset(by amount: CGFloat) -> Circle { self } }
public struct RoundedRectangle: Sendable { public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {} }
extension RoundedRectangle: Shape { nonisolated public func path(in rect: CGRect) -> Path { Path() } }
extension Shape where Self == Capsule { public static var capsule: Capsule { Capsule() } }
public struct Rectangle: Sendable { public init() {} }
extension Rectangle: Shape { nonisolated public func path(in rect: CGRect) -> Path { Path() } }
extension Shape where Self == Rectangle { public static var rect: Rectangle { Rectangle() } }
extension Shape where Self == Circle { public static var circle: Circle { Circle() } }
extension Shape where Self == RoundedRectangle { public static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius) } }

// MARK: State
extension View { public func safeAreaPadding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View { AnyV() } }
extension Font { public enum TextStyle: Hashable, Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2 } }
@propertyWrapper public struct ScaledMetric<Value: BinaryFloatingPoint> { public init(wrappedValue: Value, relativeTo style: Font.TextStyle) { self.wrappedValue = wrappedValue }; public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }; public private(set) var wrappedValue: Value }
@propertyWrapper public struct State<V> { public init(wrappedValue: V) {}; public init(initialValue: V) {}; public var wrappedValue: V { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding<V> { fatalError() } }
extension State where V: ExpressibleByNilLiteral { public init() {} }
@propertyWrapper @dynamicMemberLookup public struct Binding<Value> { public init(projectedValue: Binding<Value>) { self = projectedValue }; public subscript<T>(dynamicMember k: WritableKeyPath<Value, T>) -> Binding<T> { fatalError() }; public func animation(_ a: Animation? = nil) -> Binding<Value> { self };  public init(@_inheritActorContext get: @escaping @isolated(any) @Sendable () -> Value, @_inheritActorContext set: @escaping @isolated(any) @Sendable (Value) -> Void) {}; public var wrappedValue: Value { get { fatalError() } nonmutating set {} }; public var projectedValue: Self { self } }
public struct EnvironmentValues { public var accessibilityReduceMotion: Bool { false }; public var accessibilityReduceTransparency: Bool { false }; public var colorScheme: ColorScheme { get { .light } set {} }; public var dynamicTypeSize: DynamicTypeSize { .large } }
@propertyWrapper public struct Environment<V> { public init(_ k: KeyPath<EnvironmentValues, V>) {}; public init(_ t: V.Type) where V: AnyObject & Observable {}; public var wrappedValue: V { fatalError() } }

// MARK: Views
public struct Text: View { public init(_ k: LocalizedStringKey) {}; @_disfavoredOverload public init<S: StringProtocol>(_ s: S) {}; public var body: Never { fatalError() }
    public func font(_ f: Font?) -> Text { self }; public func monospacedDigit() -> Text { self } }
public struct Image: View, Sendable { public enum TemplateRenderingMode { case template, original }; public init(systemName: String) {}; public init(uiImage: UIImage) {}; public func renderingMode(_ m: TemplateRenderingMode?) -> Image { self }; public var body: Never { fatalError() } }
public struct Spacer: View { public init(minLength: CGFloat? = nil) {}; public var body: Never { fatalError() } }
public struct HStack<C: View>: View { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct VStack<C: View>: View { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct ZStack<C: View>: View { public init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct ScrollView<C: View>: View { public init(@ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct Button<L: View>: View { public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}; public var body: Never { fatalError() } }
extension Button where L == Text { public init(_ k: LocalizedStringKey, action: @escaping @MainActor () -> Void) {} }
public struct Label<T: View, I: View>: View { public init(@ViewBuilder title: () -> T, @ViewBuilder icon: () -> I) {}; public var body: Never { fatalError() } }
public struct Toggle<L: View>: View { public var body: Never { fatalError() } }
extension Toggle where L == Text { public init(_ k: LocalizedStringKey, isOn: Binding<Bool>) {} }
public struct ForEach<D: RandomAccessCollection, ID: Hashable, C: View>: View { public init(_ d: D, id: KeyPath<D.Element, ID>, @ViewBuilder content: @escaping (D.Element) -> C) {}; public var body: Never { fatalError() } }
public struct GeometryProxy { public var size: CGSize { .zero }; public var safeAreaInsets: EdgeInsets { fatalError() } }
public struct EdgeInsets { public var top: CGFloat, bottom: CGFloat }
public struct GeometryReader<C: View>: View { public init(@ViewBuilder content: @escaping (GeometryProxy) -> C) {}; public var body: Never { fatalError() } }
public struct Form<C: View>: View { public init(@ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct Section<H: View, C: View>: View { public init(@ViewBuilder content: () -> C, @ViewBuilder header: () -> H) {}; public var body: Never { fatalError() } }
extension Section where H == EmptyView { public init(@ViewBuilder content: () -> C) {} }
public struct NavigationStack<C: View>: View { public init(@ViewBuilder root: () -> C) {}; public var body: Never { fatalError() } }
public protocol ToolbarContent {}
public struct ToolbarItem<C: View>: ToolbarContent { public enum P { case confirmationAction }; public init(placement: P, @ViewBuilder content: () -> C) {} }
@resultBuilder public enum ToolbarContentBuilder { public static func buildBlock<C: ToolbarContent>(_ c: C) -> C { c } }
public struct AnimationTimelineSchedule { }
public struct TimelineView<S: TimelineSchedule, C: View>: View { public struct Context { public let date: Date }; public init(_ s: S, @ViewBuilder content: @escaping (TimelineViewDefaultContext) -> C) {}; public var body: Never { fatalError() } }
public typealias TimelineViewDefaultContext = TimelineView<AnimationTimelineSchedule, Never>.Context
public protocol TimelineSchedule {}
extension AnimationTimelineSchedule: TimelineSchedule {}
extension TimelineSchedule where Self == AnimationTimelineSchedule { public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> AnimationTimelineSchedule { .init() } }
public struct Canvas: View { public init(opaque: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {}; public var body: Never { fatalError() } }
public struct GraphicsContext {
    public struct BlendMode { public static var plusLighter: Self { Self() }; public static var normal: Self { Self() }; public static var clear: Self { Self() } }
    public struct Shading { public static func color(_ c: Color) -> Self { Self() }; public static func linearGradient(_ g: Gradient, startPoint: CGPoint, endPoint: CGPoint) -> Self { Self() }; public static func radialGradient(_ g: Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat) -> Self { Self() } }
    public struct Filter { public static func shadow(color: Color, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> Self { Self() } }
    public mutating func addFilter(_ f: Filter) {}; public mutating func clip(to: Path) {}
    public struct ResolvedImage { public var shading: Shading? }
    public var opacity = 1.0; public var blendMode = BlendMode.normal
    public func resolve(_ i: Image) -> ResolvedImage { fatalError() }; public func draw(_ t: Text, at: CGPoint, anchor: UnitPoint = .center) {}
    public func draw(_ i: ResolvedImage, in: CGRect) {}; public func fill(_ p: Path, with: Shading) {}; public func stroke(_ p: Path, with: Shading, style: StrokeStyle) {}; public func stroke(_ p: Path, with: Shading, lineWidth: CGFloat = 1) {}
    public mutating func scaleBy(x: CGFloat, y: CGFloat) {}; public mutating func translateBy(x: CGFloat, y: CGFloat) {}
}
public enum Visibility { case hidden, visible }
public struct BounceBehavior { public static let basedOnSize = Self() }
public struct Glass { public static let regular = Self(), clear = Self(); public func interactive(_ on: Bool = true) -> Self { self }; public func tint(_ c: Color?) -> Self { self } }
public struct Slider: View { public init<L: View>(value: Binding<Double>, in: ClosedRange<Double>, neutralValue: Double?, @ViewBuilder label: () -> L, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {}; public var body: Never { fatalError() } }
@MainActor @preconcurrency public protocol ButtonStyle { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body; typealias Configuration = ButtonStyleConfiguration }
public struct PlainStyle: ButtonStyle { nonisolated public init() {}; public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
extension ButtonStyle where Self == PlainStyle { public static var plain: PlainStyle { PlainStyle() } }
public enum TitleMode { case inline, large }

// MARK: Modifiers
extension View {
    public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { AnyV() }
    public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { AnyV() }
    public func padding(_ e: Edge.Set = .all, _ l: CGFloat? = nil) -> some View { AnyV() }; public func padding(_ l: CGFloat) -> some View { AnyV() }
    public func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { AnyV() }; public func background<S: ShapeStyle, T: Shape>(_ s: S, in shape: T) -> some View { AnyV() }; public func background<S: ShapeStyle>(_ s: S, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { AnyV() }
    public func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { AnyV() }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { AnyV() }; public func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { AnyV() }; public func opacity(_ o: Double) -> some View { AnyV() }
    public func foregroundStyle<S: ShapeStyle, T: ShapeStyle>(_ s: S, _ t: T) -> some View { AnyV() }; public func foregroundStyle<S: ShapeStyle>(_ s: S) -> some View { AnyV() }; public func tint<S: ShapeStyle>(_ s: S?) -> some View { AnyV() }; public func font(_ f: Font?) -> some View { AnyV() }; public func monospacedDigit() -> some View { AnyV() }
    public func shadow(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { AnyV() }; public func clipShape<S: Shape>(_ s: S) -> some View { AnyV() }; public func contentShape<S: Shape>(_ s: S) -> some View { AnyV() }
    public func rotationEffect(_ a: Angle) -> some View { AnyV() }; public func layoutPriority(_ d: Double) -> some View { AnyV() }; public func zIndex(_ d: Double) -> some View { AnyV() }; public func fixedSize() -> some View { AnyV() }; public func id<I: Hashable>(_ i: I) -> some View { AnyV() }
    public func transition(_ t: AnyTransition) -> some View { AnyV() }; public func contentTransition(_ t: ContentTransition) -> some View { AnyV() }; public func symbolRenderingMode(_ m: SymbolRenderingMode?) -> some View { AnyV() }; public func listRowSeparatorTint(_ c: Color?) -> some View { AnyV() }; public func grayscale(_ a: Double) -> some View { AnyV() }; public func invalidatableContent(_ i: Bool = true) -> some View { AnyV() }; public func animation<V: Equatable>(_ a: Animation?, value: V) -> some View { AnyV() }
    public func transaction(_ t: @escaping (inout Transaction) -> Void) -> some View { AnyV() }; public func allowsHitTesting(_ b: Bool) -> some View { AnyV() }; public func disabled(_ b: Bool) -> some View { AnyV() }
    public func lineLimit(_ n: Int?) -> some View { AnyV() }; public func lineLimit(_ n: Int, reservesSpace: Bool) -> some View { AnyV() }; public func minimumScaleFactor(_ f: CGFloat) -> some View { AnyV() }; public func multilineTextAlignment(_ a: TextAlignment) -> some View { AnyV() }
    public func dynamicTypeSize<R: RangeExpression>(_ r: R) -> some View where R.Bound == DynamicTypeSize { AnyV() }; public func environment<V>(_ k: WritableKeyPath<EnvironmentValues, V>, _ v: V) -> some View { AnyV() }
    public func accessibilityHidden(_ b: Bool) -> some View { AnyV() }; public func accessibilityIdentifier(_ s: String) -> some View { AnyV() }; public func accessibilityAddTraits(_ t: AccessibilityTraits) -> some View { AnyV() }
    public func accessibilityLabel(_ k: LocalizedStringKey) -> some View { AnyV() }; @_disfavoredOverload public func accessibilityLabel<S: StringProtocol>(_ s: S) -> some View { AnyV() }
    public func accessibilityValue(_ k: LocalizedStringKey) -> some View { AnyV() }; public func accessibilityValue(_ t: Text) -> some View { AnyV() }; @_disfavoredOverload public func accessibilityValue<S: StringProtocol>(_ s: S) -> some View { AnyV() }
    public func accessibilityElement(children: AccessibilityChildBehavior) -> some View { AnyV() }
    public func onChange<V: Equatable>(of v: V, initial: Bool = false, _ a: @escaping (V, V) -> Void) -> some View { AnyV() }; public func onChange<V: Equatable>(of v: V, initial: Bool = false, _ a: @escaping () -> Void) -> some View { AnyV() }
    public func task(@_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { AnyV() }; public func task<T: Equatable>(id: T, @_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { AnyV() }
    public func onGeometryChange<T: Equatable & Sendable>(for: T.Type, of: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (T) -> Void) -> some View { AnyV() }
    public func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T) -> some View { AnyV() }; public func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T, condition: @escaping (T, T) -> Bool) -> some View { AnyV() }
    public func ignoresSafeArea() -> some View { AnyV() }; public func scrollBounceBehavior(_ b: BounceBehavior) -> some View { AnyV() }; public func scrollBounceBehavior(_ b: BounceBehavior, axes: Axis.Set) -> some View { AnyV() }; public func scrollIndicators(_ v: Visibility) -> some View { AnyV() }
    public func glassEffect<S: Shape>(_ g: Glass, in: S) -> some View { AnyV() }; public func buttonStyle<S: ButtonStyle>(_ s: S) -> some View { AnyV() }
    public func navigationTitle(_ k: LocalizedStringKey) -> some View { AnyV() }; public func navigationBarTitleDisplayMode(_ m: TitleMode) -> some View { AnyV() }; public func toolbar<C: ToolbarContent>(@ToolbarContentBuilder content: () -> C) -> some View { AnyV() }
}

// MARK: UIKit and CoreGraphics
public class UIImage { public init() {}; public init?(systemName: String) {} }
public class CGColor {}
public class UIColor { public static let white = UIColor(white: 1, alpha: 1), black = UIColor(white: 0, alpha: 1), clear = UIColor(white: 0, alpha: 0); public init(white: CGFloat, alpha: CGFloat) {}; public var cgColor: CGColor { CGColor() } }
public class CFArray { public init() {} }
extension Array { public static func as_(_ a: [Element]) -> CFArray { CFArray() } }
public class CGColorSpace { public init?(name: String) {}; public static let sRGB = "" }
public class CGGradient { public init?(colorsSpace: CGColorSpace?, colors: CFArray, locations: UnsafePointer<CGFloat>?) {} }
public class CGContext { public struct Options: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue } }; public func drawRadialGradient(_ g: CGGradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint, endRadius: CGFloat, options: Options) {} }
public class RendererContext { public var cgContext: CGContext { CGContext() } }
public class UIGraphicsImageRenderer { public init(size: CGSize) {}; public func image(_ a: (RendererContext) -> Void) -> UIImage { UIImage() } }

// MARK: Transitions and modifiers
public enum TransitionPhase { case willAppear, identity, didDisappear; public var isIdentity: Bool { false } }
public struct PlaceholderContentView<T>: View { public var body: Never { fatalError() } }
public struct ModifierContent_<T>: View { public var body: Never { fatalError() } }
@MainActor @preconcurrency public protocol Transition { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency func body(content: Content, phase: TransitionPhase) -> Body; typealias Content = PlaceholderContentView<Self> }
@MainActor @preconcurrency public protocol ViewModifier { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency func body(content: Content) -> Body; typealias Content = ModifierContent_<Self> }
extension View { public func modifier<M: ViewModifier>(_ m: M) -> some View { AnyV() }; public func saturation(_ d: Double) -> some View { AnyV() }; public func accessibilityHint(_ s: String) -> some View { AnyV() } }
extension AnyTransition { public init<T: Transition>(_ t: T) {} }

// MARK: To-do page
public struct ButtonRole: Equatable, Sendable { public static let destructive = Self(), cancel = Self() }
extension Button where L == Text {
    public init(_ k: LocalizedStringKey, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
}
extension Button where L == Label<Text, Image> {
    public init(_ k: LocalizedStringKey, systemImage: String, action: @escaping @MainActor () -> Void) {}
    public init(_ k: LocalizedStringKey, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
}
extension Label where T == Text, I == Image { public init(_ k: LocalizedStringKey, systemImage: String) {}; @_disfavoredOverload public init<S: StringProtocol>(_ s: S, systemImage: String) {} }
extension Toggle { public init(isOn: Binding<Bool>, @ViewBuilder label: () -> L) {} }
extension Section where H == Text { public init(_ k: LocalizedStringKey, @ViewBuilder content: () -> C) {} }
extension ForEach where D.Element: Identifiable, ID == D.Element.ID { public init(_ d: D, @ViewBuilder content: @escaping (D.Element) -> C) {} }
public struct Menu<L: View, C: View>: View { public init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {}; public var body: Never { fatalError() } }
public struct ContentUnavailableView<L: View, D: View, A: View>: View { public init(@ViewBuilder label: () -> L, @ViewBuilder description: () -> D, @ViewBuilder actions: () -> A) {}; public var body: Never { fatalError() } }
public struct Group<C: View>: View { public init(@ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct ScrollPosition { public init(y: CGFloat) {}; public init(edge: Edge.Side) {}; public mutating func scrollTo(y: CGFloat) {} }
extension Edge { public enum Side { case top, bottom } }
public struct ScrollGeometry { public var contentOffset: CGPoint { .zero }; public var contentSize: CGSize { .zero }; public var containerSize: CGSize { .zero }; public var contentInsets: EdgeInsets { fatalError() } }
public struct MenuActionDismissBehavior { public static let disabled = Self() }
extension DynamicTypeSize { public static let xxLarge = DynamicTypeSize.xLarge }
extension View {
    public func scrollPosition(_ p: Binding<ScrollPosition>) -> some View { AnyV() }
    public func onScrollGeometryChange<T: Equatable>(for: T.Type, of: @escaping (ScrollGeometry) -> T, action: @escaping (T, T) -> Void) -> some View { AnyV() }
    public func confirmationDialog<A: View, M: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .hidden, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { AnyV() }
    public func contextMenu<C: View>(@ViewBuilder menuItems: () -> C) -> some View { AnyV() }
    public func menuActionDismissBehavior(_ b: MenuActionDismissBehavior) -> some View { AnyV() }
    public func fontWeight(_ w: Font.Weight?) -> some View { AnyV() }
    public func kerning(_ k: CGFloat) -> some View { AnyV() }
}
public struct UnevenRoundedRectangle: Shape { nonisolated public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {}; nonisolated public func path(in rect: CGRect) -> Path { Path() } }
extension AnyTransition { public func animation(_ a: Animation?) -> Self { self } }
extension Animation { public func delay(_ d: Double) -> Self { self } }
extension View { public func scaleEffect(_ s: CGFloat, anchor: UnitPoint) -> some View { AnyV() } }

// MARK: Whole app
extension Image { public init(_ name: String) {}; public func resizable() -> Image { self } }
public struct ProgressView: View { public init() {}; public var body: Never { fatalError() } }
extension DynamicTypeSize { public var isAccessibilitySize: Bool { false }; public static let accessibility3 = DynamicTypeSize.accessibility1, accessibility2 = DynamicTypeSize.accessibility1, xxxLarge = DynamicTypeSize.xLarge }
public enum ControlSize { case mini, small, regular, large }
public struct Divider: View { public init() {}; public var body: Never { fatalError() } }
public struct List<C: View>: View { public init(@ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public protocol DynamicViewContent: View {}
extension ForEach: DynamicViewContent {}
extension DynamicViewContent {
    public func onMove(perform: ((IndexSet, Int) -> Void)?) -> some DynamicViewContent { self }
    public func onDelete(perform: ((IndexSet) -> Void)?) -> some DynamicViewContent { self }
}
public struct IndexSet: Sendable, Sequence { public func makeIterator() -> IndexingIterator<[Int]> { [].makeIterator() } }
extension MutableCollection where Self: RangeReplaceableCollection { public mutating func move(fromOffsets: IndexSet, toOffset: Int) {}; public mutating func remove(atOffsets: IndexSet) {} }
public struct EditButton: View { public init() {}; public var body: Never { fatalError() } }
public enum EditMode { case inactive, transient, active; public var isEditing: Bool { false } }
extension EnvironmentValues { public var editMode: Binding<EditMode>? { get { nil } set {} }; public var openURL: OpenURLAction { OpenURLAction() }; public var dismiss: DismissAction { DismissAction() }; public var scenePhase: ScenePhase { .active }; public var defaultMinListRowHeight: CGFloat { get { 0 } set {} }; public var isEnabled: Bool { true }; public var displayScale: CGFloat { 3 } }
@MainActor public struct OpenURLAction { nonisolated init() {}; public func callAsFunction(_ u: URL) {}; public func callAsFunction(_ u: URL, completion: @escaping (Bool) -> Void) {} }
@MainActor public struct DismissAction { nonisolated init() {}; public func callAsFunction() {} }
public enum ScenePhase { case active, inactive, background }
public struct NavigationLink<L: View, D: View>: View { public init(destination: D, @ViewBuilder label: () -> L) {}; public init(@ViewBuilder destination: () -> D, @ViewBuilder label: () -> L) {}; public var body: Never { fatalError() } }
extension NavigationLink where L == Text { public init(_ k: LocalizedStringKey, destination: D) {}; public init(_ k: LocalizedStringKey, @ViewBuilder destination: () -> D) {} }
public struct Picker<L: View, S: Hashable, C: View>: View { public init(selection: Binding<S>, @ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {}; public var body: Never { fatalError() } }
extension Picker where L == Text { public init(_ k: LocalizedStringKey, selection: Binding<S>, @ViewBuilder content: () -> C) {} }
public protocol PickerStyle {}; public struct AnyPickerStyle: PickerStyle {}
extension PickerStyle where Self == AnyPickerStyle { public static var segmented: AnyPickerStyle { .init() }; public static var inline: AnyPickerStyle { .init() }; public static var menu: AnyPickerStyle { .init() }; public static var navigationLink: AnyPickerStyle { .init() }; public static var wheel: AnyPickerStyle { .init() } }
public struct DatePicker<L: View>: View { public struct Components: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static var date: Self { Self(rawValue: 1) }; public static var hourAndMinute: Self { Self(rawValue: 2) } }; public var body: Never { fatalError() } }
extension DatePicker where L == Text { public init(_ k: LocalizedStringKey, selection: Binding<Date>, displayedComponents: Components = [.date, .hourAndMinute]) {}; public init(_ k: LocalizedStringKey, selection: Binding<Date>, in: PartialRangeFrom<Date>, displayedComponents: Components = [.date, .hourAndMinute]) {} }
public protocol DatePickerStyle {}; public struct GraphicalStyle: DatePickerStyle {}; extension DatePickerStyle where Self == GraphicalStyle { public static var graphical: GraphicalStyle { .init() } }
public struct TextField<L: View>: View { public var body: Never { fatalError() } }
extension TextField where L == Text { public init(_ k: LocalizedStringKey, text: Binding<String>) {}; public init(_ k: LocalizedStringKey, text: Binding<String>, axis: Axis) {}; public init(_ k: LocalizedStringKey, text: Binding<String>, prompt: Text?) {}; public init(_ k: LocalizedStringKey, text: Binding<String>, prompt: Text?, axis: Axis) {} }
public enum Axis { case horizontal, vertical; public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let horizontal = Self(rawValue: 1), vertical = Self(rawValue: 2) } }
extension ScrollView { public init(_ a: Axis.Set, showsIndicators: Bool = true, @ViewBuilder content: () -> C) {} }
public struct LabeledContent<L: View, C: View>: View { public var body: Never { fatalError() } }
extension LabeledContent where L == Text { public init(_ k: LocalizedStringKey, @ViewBuilder content: () -> C) {} }
extension LabeledContent where L == Text, C == Text { public init<S: StringProtocol>(_ k: LocalizedStringKey, value: S) {} }
extension Section { public init(@ViewBuilder content: () -> C, @ViewBuilder footer: () -> some View) where H == EmptyView {}; public init(@ViewBuilder content: () -> C, @ViewBuilder header: () -> H, @ViewBuilder footer: () -> some View) {} }
extension ToolbarItem.P { public static var cancellationAction: Self { .confirmationAction }; public static var topBarLeading: Self { .confirmationAction }; public static var topBarTrailing: Self { .confirmationAction }; public static var primaryAction: Self { .confirmationAction }; public static var principal: Self { .confirmationAction }; public static var keyboard: Self { .confirmationAction }; public static var bottomBar: Self { .confirmationAction } }
extension ToolbarContentBuilder { public static func buildBlock<A: ToolbarContent, B: ToolbarContent>(_ a: A, _ b: B) -> A { a }; public static func buildIf<C: ToolbarContent>(_ c: C?) -> C? { c }; public static func buildBlock<A: ToolbarContent, B: ToolbarContent, C: ToolbarContent>(_ a: A, _ b: B, _ c: C) -> A { a } }
extension Optional: ToolbarContent where Wrapped: ToolbarContent {}
@propertyWrapper @dynamicMemberLookup @MainActor public struct Bindable<V: AnyObject & Observable> { public init(wrappedValue: V) { self.wrappedValue = wrappedValue }; public var wrappedValue: V; public var projectedValue: Bindable<V> { self }; public subscript<T>(dynamicMember k: ReferenceWritableKeyPath<V, T>) -> Binding<T> { fatalError() } }
@propertyWrapper public struct Namespace { public struct ID: Hashable, Sendable {}; public init() {}; public var wrappedValue: ID { ID() } }
@propertyWrapper public struct FocusState<V: Hashable> { public struct B {}; public init() where V == Bool {}; public init<T: Hashable>() where V == T? {}; public var wrappedValue: V { get { fatalError() } nonmutating set {} }; public var projectedValue: B { B() } }

public struct RadialGradient: ShapeStyle, View { public init(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {}; public init(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {}; public var body: Never { fatalError() } }
extension LinearGradient { public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {} }
public struct Material: ShapeStyle { public static let u = Self() }; extension ShapeStyle where Self == Material { public static var ultraThinMaterial: Material { .init() }; public static var regularMaterial: Material { .init() } }
extension Color { nonisolated public init(uiColor: UIColor) { self.init("") }; nonisolated public init(hue: Double, saturation: Double, brightness: Double) { self.init("") } }
extension ShapeStyle where Self == Color { public static var orange: Color { .init("") }; public static var red: Color { .init("") }; public static var secondary: Color { .init("") }; public static var primary: Color { .init("") }; public static var green: Color { .init("") } }
public protocol Scene {}; @resultBuilder public enum SceneBuilder { public static func buildBlock<C: Scene>(_ c: C) -> C { c } }
public struct WindowGroup<C: View>: Scene { public init(@ViewBuilder content: () -> C) {} }
@MainActor @preconcurrency public protocol App { associatedtype Body: Scene; @SceneBuilder @MainActor @preconcurrency var body: Body { get }; @MainActor init() }; extension App { @MainActor public static func main() {} }
public struct ShareLink<L: View>: View { public init<T, P>(item: T, preview: P, @ViewBuilder label: () -> L) {}; public var body: Never { fatalError() } }
public struct SharePreview { public init(_ s: String, icon: Image) {}; public init(_ s: String) {} }
public struct KeyframeTrackContent { }
extension Animation { public static func linear(duration: Double) -> Self { Self() }; public static func easeOut(duration: Double) -> Self { Self() }; public static func easeIn(duration: Double) -> Self { Self() }; public static func bouncy(duration: Double, extraBounce: Double = 0) -> Self { Self() }; public func repeatForever(autoreverses: Bool = true) -> Self { self }; public func speed(_ d: Double) -> Self { self } }
extension Font { public static let title = Self(), title2 = Self(), callout = Self(), caption = Self(); public func monospaced() -> Self { self }; public func monospacedDigit() -> Self { self } }
extension Font.Weight { public static let light = Font.Weight.regular, heavy = Font.Weight.bold }
extension SensoryFeedback { public enum Weight { case light, medium, heavy }; public static func impact(weight: Weight = .medium, intensity: Double = 1) -> Self { Self() }; public static let increase = Self(), decrease = Self() }
extension AccessibilityTraits { public static let updatesFrequently = Self(rawValue: 128), isImage = Self(rawValue: 256) }
extension TimelineSchedule where Self == AnimationTimelineSchedule { public static var everyMinute: AnimationTimelineSchedule { .init() }; public static func periodic(from: Date, by: Double) -> AnimationTimelineSchedule { .init() } }
extension ContentTransition { public struct SymbolEffect { public static let replace = Self() }; public static func symbolEffect(_ e: SymbolEffect) -> Self { Self() }; public static let identity = Self(), interpolate = Self() }
extension Text { public init(_ d: Date, format: Date.FormatStyle) {}; public func fontWeight(_ w: Font.Weight?) -> Text { self }; public func foregroundStyle<S: ShapeStyle>(_ s: S) -> Text { self }; public func kerning(_ k: CGFloat) -> Text { self }; public func tracking(_ k: CGFloat) -> Text { self }; public static func + (a: Text, b: Text) -> Text { a } }
public struct NavigationTransitionStyle { public static func zoom<ID: Hashable>(sourceID: ID, in n: Namespace.ID) -> Self { Self() } }
public struct SourceConfiguration { public func background(_ c: Color) -> Self { self }; public func clipShape(_ r: RoundedRectangle) -> Self { self } }
public struct SearchPlacement { public enum D { case always }; public static func navigationBarDrawer(displayMode: D) -> Self { Self() } }
public struct DismissesKeyboard { public static let interactively = Self() }
public struct ButtonStyleConfiguration { public struct Label: View { public var body: Never { fatalError() } }; public var label: Label; public var isPressed: Bool; public var role: ButtonRole? }
public struct ViewDimensions {}
public struct UTType: Sendable { public static let folder = Self(), json = Self(); public init(exportedAs: String) {}; init() {} }
extension GeometryProxy { public func frame(in: CoordinateSpaceKind) -> CGRect { .zero } }
public enum CoordinateSpaceKind { case global, local, named(String) }
extension View { public func coordinateSpace(_ s: CoordinateSpaceKind) -> some View { AnyV() } }
extension View {
    public func alert<A: View, M: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { AnyV() }
    public func alert<T, A: View, M: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { AnyV() }
    public func confirmationDialog<A: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .hidden, @ViewBuilder actions: () -> A) -> some View { AnyV() }
    public func confirmationDialog<T, A: View, M: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .hidden, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { AnyV() }
    public func sheet<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { AnyV() }
    public func sheet<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { AnyV() }
    public func fullScreenCover<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { AnyV() }
    public func navigationDestination<I: Hashable, C: View>(item: Binding<I?>, @ViewBuilder destination: @escaping (I) -> C) -> some View { AnyV() }
    public func navigationTransition(_ s: NavigationTransitionStyle) -> some View { AnyV() }
    public func matchedTransitionSource<ID: Hashable>(id: ID, in n: Namespace.ID, configuration: (SourceConfiguration) -> SourceConfiguration) -> some View { AnyV() }
    public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], onCompletion: @escaping (Result<URL, Error>) -> Void) -> some View { AnyV() }
    public func onOpenURL(perform: @escaping (URL) -> Void) -> some View { AnyV() }
    public func preferredColorScheme(_ c: ColorScheme?) -> some View { AnyV() }
    public func environment<T: AnyObject & Observable>(_ o: T?) -> some View { AnyV() }
    public func pickerStyle<S: PickerStyle>(_ s: S) -> some View { AnyV() }; public func datePickerStyle<S: DatePickerStyle>(_ s: S) -> some View { AnyV() }; public func labelsHidden() -> some View { AnyV() }
    public func controlSize(_ c: ControlSize) -> some View { AnyV() }; public func scaledToFit() -> some View { AnyV() }; public func scrollClipDisabled(_ b: Bool = true) -> some View { AnyV() }
    public func listRowBackground<V: View>(_ v: V?) -> some View { AnyV() }; public func listRowSeparator(_ v: Visibility) -> some View { AnyV() }; public func listRowInsets(_ e: EdgeInsets?) -> some View { AnyV() }; public func listRowSpacing(_ s: CGFloat?) -> some View { AnyV() }; public func listSectionSpacing(_ s: CGFloat) -> some View { AnyV() }
    public func scrollContentBackground(_ v: Visibility) -> some View { AnyV() }; public func scrollDismissesKeyboard(_ d: DismissesKeyboard) -> some View { AnyV() }; public func searchable(text: Binding<String>, placement: SearchPlacement, prompt: LocalizedStringKey) -> some View { AnyV() }; public func searchable(text: Binding<String>, prompt: LocalizedStringKey) -> some View { AnyV() }
    public func submitLabel(_ s: SubmitLabel) -> some View { AnyV() }; public func onSubmit(_ a: @escaping () -> Void) -> some View { AnyV() }; public func autocorrectionDisabled(_ b: Bool = true) -> some View { AnyV() }; public func textCase(_ c: Text.Case?) -> some View { AnyV() }
    public func focused(_ b: FocusState<Bool>.B) -> some View { AnyV() }; public func focused<V: Hashable>(_ b: FocusState<V?>.B, equals: V) -> some View { AnyV() }
    public func clipped(antialiased: Bool = false) -> some View { AnyV() }; public func interactiveDismissDisabled(_ b: Bool = true) -> some View { AnyV() }; public func geometryGroup() -> some View { AnyV() }; public func fixedSize(horizontal: Bool, vertical: Bool) -> some View { AnyV() }; public func contentMargins(_ e: Edge.Set, _ l: CGFloat?) -> some View { AnyV() }
    public func mask<V: View>(alignment: Alignment = .center, @ViewBuilder _ v: () -> V) -> some View { AnyV() }; public func buttonRepeatBehavior(_ b: RepeatBehavior) -> some View { AnyV() }
    public func ignoresSafeArea(_ r: SafeAreaKind = .all, edges: Edge.Set = .all) -> some View { AnyV() }; public func safeAreaInset<V: View>(edge: VerticalEdge, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { AnyV() }
    public func onAppear(perform: (() -> Void)? = nil) -> some View { AnyV() }; public func onDisappear(perform: (() -> Void)? = nil) -> some View { AnyV() }; public func tag<T: Hashable>(_ i: T) -> some View { AnyV() }
    public func blur(radius: CGFloat) -> some View { AnyV() }; public func compositingGroup() -> some View { AnyV() }; public func drawingGroup() -> some View { AnyV() }; public func tracking(_ k: CGFloat) -> some View { AnyV() }; public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1) -> some View { AnyV() }; public func overlay<S: ShapeStyle>(_ s: S) -> some View { AnyV() }
    public func aspectRatio(_ r: CGFloat?, contentMode: ContentMode) -> some View { AnyV() }; public func presentationDetents(_ d: Set<PresentationDetent>) -> some View { AnyV() }; public func gesture<G>(_ g: G) -> some View { AnyV() }; public func bold(_ b: Bool = true) -> some View { AnyV() }; public func underline(_ b: Bool = true) -> some View { AnyV() }
    public func accessibilityAction(named: LocalizedStringKey, _ a: @escaping () -> Void) -> some View { AnyV() }; public func accessibilityAdjustableAction(_ a: @escaping (AccessibilityAdjustmentDirection) -> Void) -> some View { AnyV() }; public func accessibilityLabel(_ t: Text) -> some View { AnyV() }; public func accessibilityRemoveTraits(_ t: AccessibilityTraits) -> some View { AnyV() }; public func accessibilitySortPriority(_ d: Double) -> some View { AnyV() }
}
public struct Placeholder: View { public var body: Never { fatalError() } }
public enum ContentMode { case fit, fill }; public struct PresentationDetent: Hashable { public static let medium = Self(), large = Self(); public static func height(_ h: CGFloat) -> Self { Self() } }
public enum AccessibilityAdjustmentDirection { case increment, decrement }
public enum VerticalEdge { case top, bottom }; public enum SafeAreaKind { case all, keyboard, container }; public struct RepeatBehavior { public static let enabled = Self() }; public enum SubmitLabel { case done, next, search }
extension Text { public enum Case { case uppercase, lowercase } }
extension View { public func sensoryFeedback<T: Equatable>(trigger: T, _ f: @escaping (T, T) -> SensoryFeedback?) -> some View { AnyV() } }
extension Text { public func strikethrough(_ on: Bool = true, color: Color? = nil) -> Text { self } }
extension EdgeInsets { public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) { self.init(top: top, bottom: bottom) } }
@MainActor public class UIApplication { public enum State { case active, inactive, background }; public var applicationState: State { .active }; public static let shared = UIApplication(); public var alternateIconName: String? { nil }; public func setAlternateIconName(_ s: String?) async throws {}; public static let openNotificationSettingsURLString = ""; public static let openSettingsURLString = ""; public var isProtectedDataAvailable: Bool { true }
    public func beginBackgroundTask(expirationHandler: (() -> Void)? = nil) -> UIBackgroundTaskIdentifier { .invalid }; public func endBackgroundTask(_ i: UIBackgroundTaskIdentifier) {} }
public struct UIBackgroundTaskIdentifier: Equatable, Sendable { public static let invalid = Self() }
public class UITraitCollection { public enum S { case dark, light }; public var userInterfaceStyle: S { .light } }
extension UIColor { public convenience init(_ f: @escaping (UITraitCollection) -> UIColor) { self.init(white: 0, alpha: 0) }; public convenience init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { self.init(white: 0, alpha: 0) }; public convenience init(cgColor: CGColor) { self.init(white: 0, alpha: 0) } }

extension View {
    @_disfavoredOverload public func background<V: View>(_ v: V, alignment: Alignment = .center) -> some View { AnyV() }
    public func tint(_ c: Color?) -> some View { AnyV() }
}
extension AnyTransition { public static var scale: AnyTransition { AnyTransition() } }

extension View { public func scaleEffect(_ s: CGFloat) -> some View { AnyV() } }
public struct Stepper<L: View>: View { public var body: Never { fatalError() } }
extension View { public func lineLimit(_ r: ClosedRange<Int>) -> some View { AnyV() }; public func lineLimit(_ r: PartialRangeFrom<Int>) -> some View { AnyV() } }
@MainActor public struct ScrollViewProxy { public func scrollTo<T: Hashable>(_ i: T, anchor: UnitPoint? = nil) {} }
public struct ScrollViewReader<C: View>: View { public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> C) {}; public var body: Never { fatalError() } }
extension ContentUnavailableView where L == Text, D == Text, A == EmptyView { public static func search(text: String) -> Self { fatalError() }; public static var search: Self { fatalError() } }
public struct ContentMarginPlacement { public static let scrollContent = Self(), automatic = Self() }
extension View { public func contentMargins(_ e: Edge.Set, _ l: CGFloat?, for: ContentMarginPlacement) -> some View { AnyV() } }
public struct LazyHStack<C: View>: View { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct LazyVStack<C: View>: View { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct GridItem { public enum Size { case flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), fixed(CGFloat), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }; public init(_ s: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {} }
public struct LazyVGrid<C: View>: View { public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct LazyHGrid<C: View>: View { public init(rows: [GridItem], alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }

extension View { public func accessibilityElement() -> some View { AnyV() } }
public struct BarStyle: ShapeStyle {}
extension ShapeStyle where Self == BarStyle { public static var bar: BarStyle { .init() } }
extension ContentUnavailableView where L == Label<Text, Image>, D == Text?, A == EmptyView { public init(_ k: LocalizedStringKey, systemImage: String, description: Text? = nil) {}; @_disfavoredOverload public init<S: StringProtocol>(_ s: S, systemImage: String, description: Text? = nil) {} }
extension View { @_disfavoredOverload public func navigationTitle<S: StringProtocol>(_ s: S) -> some View { AnyV() } }
public protocol Transferable: Sendable { associatedtype Representation: TransferRepresentation; @TransferRepresentationBuilder static var transferRepresentation: Representation { get } }
public protocol TransferRepresentation: Sendable {}
@resultBuilder public enum TransferRepresentationBuilder { public static func buildBlock<C: TransferRepresentation>(_ c: C) -> C { c } }
public struct SentTransferredFile: Sendable { public init(_ u: URL) {} }
public struct FileRepresentation<T: Transferable>: TransferRepresentation { public init(exportedContentType: UTType, exporting: @escaping @Sendable (T) async throws -> SentTransferredFile) {}; public func suggestedFileName(_ f: @escaping @Sendable (T) -> String?) -> some TransferRepresentation { self } }
extension Button where L == Text { @_disfavoredOverload public init<S: StringProtocol>(_ s: S, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) {} }
extension List { public init<D: RandomAccessCollection, R: View>(_ d: D, @ViewBuilder rowContent: @escaping (D.Element) -> R) where D.Element: Identifiable, C == Never {} }
extension Binding: @unchecked Sendable where Value: Sendable {}
extension AnyTransition { public static var blurReplace: AnyTransition { AnyTransition() } }
public struct BlurReplace: Transition { public init() {}; public func body(content: Content, phase: TransitionPhase) -> some View { EmptyView() } }
extension Transition where Self == BlurReplace { public static var blurReplace: BlurReplace { .init() } }
public struct ViewSymbolEffect: Sendable { public static let bounce = Self(), pulse = Self(), wiggle = Self() }
extension View { public func symbolEffect<T: Equatable>(_ e: ViewSymbolEffect, value: T) -> some View { AnyV() } }
extension ProgressView { public init(value: Double?, total: Double = 1) {}; public init(_ k: LocalizedStringKey) {} }
extension ContentTransition { public static func numericText(value: Double) -> Self { Self() } }
public struct GlassButton: ButtonStyle { nonisolated public init() {}; public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
extension ButtonStyle where Self == GlassButton { public static var glass: GlassButton { .init() }; public static var glassProminent: GlassButton { .init() } }
extension ButtonStyle where Self == PlainStyle { public static var borderless: PlainStyle { .init() }; public static var bordered: PlainStyle { .init() }; public static var borderedProminent: PlainStyle { .init() } }
extension Font { public func bold() -> Self { self } }
extension Binding: Sequence where Value: MutableCollection { public typealias Element = Binding<Value.Element>; public typealias Iterator = IndexingIterator<Binding<Value>> }
extension Binding: Collection where Value: MutableCollection { public typealias Index = Value.Index; public var startIndex: Value.Index { fatalError() }; public var endIndex: Value.Index { fatalError() }; public func index(after i: Value.Index) -> Value.Index { fatalError() }; public subscript(p: Value.Index) -> Binding<Value.Element> { fatalError() } }
extension Binding: BidirectionalCollection where Value: BidirectionalCollection & MutableCollection { public func index(before i: Value.Index) -> Value.Index { fatalError() } }
extension Binding: RandomAccessCollection where Value: RandomAccessCollection & MutableCollection {}
extension Binding: Identifiable where Value: Identifiable { public var id: Value.ID { fatalError() } }

public struct CubicKeyframe<V> { public init(_ v: V, duration: Double) {} }
public struct LinearKeyframe<V> { public init(_ v: V, duration: Double) {} }
public struct SpringKeyframe<V> { public init(_ v: V, duration: Double? = nil, spring: Int = 0) {} }
@resultBuilder public enum KeyframeBuilder { public static func buildBlock<each C>(_ c: repeat each C) -> Int { 0 } }
public struct KeyframeTrack<Root, V> { public init(_ k: WritableKeyPath<Root, V>, @KeyframeBuilder content: () -> Int) {} }
@resultBuilder public enum KeyframesBuilder<Root> { public static func buildExpression<V>(_ t: KeyframeTrack<Root, V>) -> Int { 0 }; public static func buildBlock(_ c: Int...) -> Int { 0 } }
extension View { public func keyframeAnimator<R, T: Equatable, C: View>(initialValue: R, trigger: T, @ViewBuilder content: @escaping (Placeholder, R) -> C, @KeyframesBuilder<R> keyframes: @escaping (R) -> Int) -> some View { AnyV() }
    public func rotationEffect(_ a: Angle, anchor: UnitPoint) -> some View { AnyV() } }
public struct KeyframeAnimator<R, T: Equatable, C: View>: View { public init(initialValue: R, trigger: T, @ViewBuilder content: @escaping (R) -> C, @KeyframesBuilder<R> keyframes: @escaping (R) -> Int) {}; public var body: Never { fatalError() } }
extension UnitPoint { public static let bottomTrailing = top, bottomLeading = top, topLeading = top, topTrailing = top }
extension Path { public mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool) {}; public mutating func addArc(tangent1End: CGPoint, tangent2End: CGPoint, radius: CGFloat) {}; public mutating func addCurve(to: CGPoint, control1: CGPoint, control2: CGPoint) {}; public mutating func addRect(_ r: CGRect) {}; public mutating func addPath(_ p: Path) {} }
extension View {
    public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint) -> some View { AnyV() }
    public func swipeActions<C: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> C) -> some View { AnyV() }
    public func offset(y: CGFloat, x: CGFloat) -> some View { AnyV() }
}
public enum HorizontalEdge { case leading, trailing }
extension KeyframesBuilder { public static func buildExpression(_ t: CubicKeyframe<Root>) -> Int { 0 }; public static func buildExpression(_ t: LinearKeyframe<Root>) -> Int { 0 }; public static func buildExpression(_ t: SpringKeyframe<Root>) -> Int { 0 } }
extension SpringKeyframe { public init(_ v: V, duration: Double? = nil, spring: SpringKind) {} }
public struct SpringKind { public static let bouncy = Self(), smooth = Self(), snappy = Self(); public static func bouncy(duration: Double = 0.5, extraBounce: Double = 0) -> Self { Self() } }
extension ContentUnavailableView where A == EmptyView { public init(@ViewBuilder label: () -> L, @ViewBuilder description: () -> D) {} }
@MainActor public enum UIAccessibility { public static var isReduceMotionEnabled: Bool { false }; public enum Notification { case screenChanged, layoutChanged }; public static func post(notification: Notification, argument: Any?) {} }
public protocol VectorArithmetic {}
extension Double: VectorArithmetic {}
extension CGFloat: VectorArithmetic {}
public struct AnimatablePair<A: VectorArithmetic, B: VectorArithmetic>: VectorArithmetic, Sendable where A: Sendable, B: Sendable { public var first: A; public var second: B; public init(_ a: A, _ b: B) { first = a; second = b } }
public protocol InsettableShape: Shape { associatedtype InsetShape: InsettableShape; nonisolated func inset(by amount: CGFloat) -> InsetShape }

extension View { public func navigationDestination<C: View>(isPresented: Binding<Bool>, @ViewBuilder destination: () -> C) -> some View { AnyV() }; public func listStyle(_ s: ListStyleKind) -> some View { AnyV() } }
public struct ListStyleKind { public static let plain = Self(), insetGrouped = Self() }
extension Shape { public func trim(from: CGFloat = 0, to: CGFloat = 1) -> some Shape { Path() } }
extension View { public func accessibilityHint(_ k: LocalizedStringKey) -> some View { AnyV() } }
public struct MoveKeyframe<V> { public init(_ v: V) {} }
public struct Spring: Sendable { public init(duration: Double = 0.5, bounce: Double = 0) {} }
extension SpringKeyframe { public init(_ v: V, duration: Double? = nil, spring: Spring) {} }
public struct ViewThatFits<C: View>: View { public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> C) {}; public var body: some View { AnyV() } }
// Cards that slide, and rows that are slid.
public protocol Gesture<Value> { associatedtype Value }
public struct DragGesture: Gesture { public struct Value: Equatable, Sendable { public var translation: CGSize { .zero }; public var location: CGPoint { .zero } }; public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpaceKind = .local) {} }
public struct ChangedGesture<G: Gesture>: Gesture { public typealias Value = G.Value }
extension Gesture {
    @MainActor public func onChanged(_ a: @escaping (Value) -> Void) -> ChangedGesture<Self> { .init() }; @MainActor public func onEnded(_ a: @escaping (Value) -> Void) -> ChangedGesture<Self> { .init() }
    @MainActor public func updating<S>(_ s: GestureState<S>, body: @escaping (Value, inout S, inout Transaction) -> Void) -> ChangedGesture<Self> { .init() }
}
@propertyWrapper public struct GestureState<Value> { public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }; public let wrappedValue: Value; public var projectedValue: GestureState<Value> { self } }
public protocol VisualEffect: Sendable {}
public struct EmptyVisualEffect: VisualEffect {}
extension VisualEffect {
    public func brightness(_ amount: Double) -> some VisualEffect { EmptyVisualEffect() }
    public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some VisualEffect { EmptyVisualEffect() }; public func opacity(_ o: Double) -> some VisualEffect { EmptyVisualEffect() }; public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some VisualEffect { EmptyVisualEffect() }
    public func rotation3DEffect(_ a: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some VisualEffect { EmptyVisualEffect() }
}
extension View { public func visualEffect<V: VisualEffect>(_ e: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> V) -> some View { AnyV() } }
public struct ScrollTransitionPhase { public var value: Double { 0 }; public var isIdentity: Bool { true } }
extension View {
    public func highPriorityGesture<G: Gesture>(_ g: G) -> some View { AnyV() }
    public func scrollTransition<V: VisualEffect>(axis: Axis? = nil, transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> V) -> some View { AnyV() }
}
public protocol Layout {}
public struct HStackLayout: Layout { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {} }
public struct VStackLayout: Layout { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {} }
public struct AnyLayout: Layout { public init<L: Layout>(_ l: L) {}; @MainActor public func callAsFunction<V: View>(@ViewBuilder _ content: () -> V) -> some View { AnyV() } }
public struct AccessibilityActionKind { public static let escape = Self() }
extension View {
    public func onTapGesture(count: Int = 1, perform: @escaping () -> Void) -> some View { AnyV() }
    public func accessibilityAction(_ k: AccessibilityActionKind, _ a: @escaping () -> Void) -> some View { AnyV() }
}
extension Picker where L == Label<Text, Image> { public init(_ k: LocalizedStringKey, systemImage: String, selection: Binding<S>, @ViewBuilder content: () -> C) {} }
public struct ScrollTargets { public enum Limit { case always, automatic, never }; public static func viewAligned(limitBehavior: Limit) -> Self { .init() } }
extension View {
    public func scrollTargetBehavior(_ b: ScrollTargets) -> some View { AnyV() }; public func scrollTargetLayout(isEnabled: Bool = true) -> some View { AnyV() }
    public func containerRelativeFrame(_ a: Axis.Set, alignment: Alignment = .center) -> some View { AnyV() }
    public func scrollPosition<I: Hashable>(id: Binding<I?>, anchor: UnitPoint? = nil) -> some View { AnyV() }; public func scrollDisabled(_ b: Bool) -> some View { AnyV() }
}
public struct ScrollAnchorRole { public static let initialOffset = Self() }
extension View { public func defaultScrollAnchor(_ a: UnitPoint?, for: ScrollAnchorRole) -> some View { AnyV() } }
extension View { public func matchedGeometryEffect<I: Hashable>(id: I, in: Namespace.ID, isSource: Bool = true) -> some View { AnyV() } }
extension View { public func hidden() -> some View { AnyV() } }
extension View { public func animation<V: View>(_ a: Animation?, @ViewBuilder body: (AnyV) -> V) -> some View { AnyV() } }
extension ProcessInfo { public var isLowPowerModeEnabled: Bool { false } }
extension View where Self: Equatable { public func equatable() -> some View { AnyV() } }
public struct VariableColorEffect { public static let variableColor = Self(); public var iterative: Self { self } }
extension View { public func symbolEffect(_ e: VariableColorEffect, isActive: Bool) -> some View { AnyV() } }

extension Color { nonisolated public init(red: Double, green: Double, blue: Double) { self.init(.sRGB, red: red, green: green, blue: blue) } }
public struct ProgressViewStyleKind { public static let circular = Self(), linear = Self() }
extension ProgressView {
    public init<L: View, C: View>(timerInterval: ClosedRange<Date>, countsDown: Bool = true, @ViewBuilder label: () -> L, @ViewBuilder currentValueLabel: () -> C) { fatalError() }
}
extension View { public func progressViewStyle(_ s: ProgressViewStyleKind) -> some View { AnyV() } }

// MARK: Views and layers of UIKit

@MainActor open class UIView {
    public init() {}
    public var bounds: CGRect { .zero }; public var layer: CALayer { CALayer() }; public var traitCollection: UITraitCollection { UITraitCollection() }
    public func addSubview(_ v: UIView) {}; public func removeFromSuperview() {}; public func snapshotView(afterScreenUpdates: Bool) -> UIView? { nil }
}
@MainActor public class UIWindow: UIView { @discardableResult public func endEditing(_ force: Bool) -> Bool { true };}
@MainActor public class UIScene: @MainActor Hashable { public static func == (a: UIScene, b: UIScene) -> Bool { a === b }; public func hash(into h: inout Hasher) {} }
@MainActor public class UIWindowScene: UIScene { public var keyWindow: UIWindow? { nil } }
extension UIApplication { public var connectedScenes: [UIScene] { [] } }
public class CALayer { public init() {}; public var mask: CALayer?; public func addSublayer(_ l: CALayer) {}; public func removeFromSuperlayer() {}; public func add(_ a: CAAnimation, forKey: String?) {} }
public struct CAShapeLayerFillRule { public static let evenOdd = Self() }
public class CAShapeLayer: CALayer { public var path: CGPath?; public var fillRule = CAShapeLayerFillRule(); public var fillColor: CGColor?; public var strokeColor: CGColor?; public var lineWidth: CGFloat = 1 }
public class CAAnimation { public var duration = 0.0 }
public class CAKeyframeAnimation: CAAnimation { public init(keyPath: String?) {}; public var values: [Any]? }
public class CATransaction { public class func begin() {}; public class func commit() {}; public class func setCompletionBlock(_ b: (() -> Void)?) {} }
public class CGPath {}
public class CGMutablePath: CGPath { public override init() {}; public func addLines(between: [CGPoint]) {}; public func closeSubpath() {}; public func addRect(_ r: CGRect) {}; public func addPath(_ p: CGPath) {} }
public struct SymbolRenderingMode { public static let palette = Self(), monochrome = Self(), hierarchical = Self() }
public struct EllipticalGradient: ShapeStyle, View { public init(stops: [Gradient.Stop], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) {}; public var body: some View { AnyV() } }

public struct ToggleStyleConfiguration { public struct Label: View { public var body: Never { fatalError() } }; public let label = Label(); @Binding public var isOn: Bool }
@MainActor @preconcurrency public protocol ToggleStyle { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body; typealias Configuration = ToggleStyleConfiguration }
extension View { public func toggleStyle<S: ToggleStyle>(_ s: S) -> some View { AnyV() }; public func accessibilityRepresentation<V: View>(@ViewBuilder representation: () -> V) -> some View { AnyV() } }
