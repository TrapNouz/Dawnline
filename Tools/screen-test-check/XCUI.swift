// Just enough of Apple's screen test tools to check the types of the tests on Linux. Nothing here runs.
import Foundation
import XCTest
struct CGVector { var dx: CGFloat; var dy: CGFloat }
@MainActor class XCUIElementQuery {
    subscript(_ key: String) -> XCUIElement { fatalError() }
    var firstMatch: XCUIElement { fatalError() }
    var count: Int { 0 }
    var element: XCUIElement { fatalError() }
    var allElementsBoundByIndex: [XCUIElement] { [] }
    func element(boundBy: Int) -> XCUIElement { fatalError() }
    func matching(_ p: NSPredicate) -> XCUIElementQuery { self }
    func matching(identifier: String) -> XCUIElementQuery { self }
    func containing(_ p: NSPredicate) -> XCUIElementQuery { self }
    func descendants(matching: XCUIElement.ElementType) -> XCUIElementQuery { self }
}
extension XCUIElementQuery {
    var buttons: XCUIElementQuery { self }; var staticTexts: XCUIElementQuery { self }; var switches: XCUIElementQuery { self }; var sliders: XCUIElementQuery { self }
    var navigationBars: XCUIElementQuery { self }; var alerts: XCUIElementQuery { self }; var keyboards: XCUIElementQuery { self }
}
@MainActor class XCUICoordinate {
    func tap() {}
    func press(forDuration: TimeInterval) {}
    func press(forDuration: TimeInterval, thenDragTo: XCUICoordinate) {}
    func press(forDuration: TimeInterval, thenDragTo: XCUICoordinate, withVelocity: XCUIGestureVelocity, thenHoldForDuration: TimeInterval) {}
    func withOffset(_ v: CGVector) -> XCUICoordinate { self }
}
struct XCUIGestureVelocity: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    static let slow = Self(), fast = Self(), `default` = Self()
    init() {}; init(floatLiteral: Double) {}; init(integerLiteral: Int) {}
}
class XCUIScreenshot { var pngRepresentation: Data { Data() } }
@MainActor class XCUIElement {
    enum ElementType { case any, button, staticText, cell, other, image, `switch` }
    init() {}
    var exists: Bool { false }; var isHittable: Bool { false }; var isSelected: Bool { false }; var isEnabled: Bool { false }
    var frame: CGRect { .zero }; var label: String { "" }; var value: Any? { nil }; var identifier: String { "" }; var elementType: ElementType { .any }
    var firstMatch: XCUIElement { self }
    var debugDescription: String { "" }
    func q() -> XCUIElementQuery { fatalError() }
    var buttons: XCUIElementQuery { q() }; var staticTexts: XCUIElementQuery { q() }; var switches: XCUIElementQuery { q() }; var sliders: XCUIElementQuery { q() }; var navigationBars: XCUIElementQuery { q() }
    var alerts: XCUIElementQuery { q() }; var keyboards: XCUIElementQuery { q() }; var keys: XCUIElementQuery { q() }; var segmentedControls: XCUIElementQuery { q() }
    var collectionViews: XCUIElementQuery { q() }; var searchFields: XCUIElementQuery { q() }; var otherElements: XCUIElementQuery { q() }; var datePickers: XCUIElementQuery { q() }
    var scrollViews: XCUIElementQuery { q() }; var textFields: XCUIElementQuery { q() }; var textViews: XCUIElementQuery { q() }; var images: XCUIElementQuery { q() }; var cells: XCUIElementQuery { q() }; var pickerWheels: XCUIElementQuery { q() }; var sheets: XCUIElementQuery { q() }; var menus: XCUIElementQuery { q() }; var windows: XCUIElementQuery { q() }
    func descendants(matching: ElementType) -> XCUIElementQuery { q() }
    func waitForExistence(timeout: TimeInterval) -> Bool { false }
    func waitForNonExistence(timeout: TimeInterval) -> Bool { false }
    func wait<V: Equatable>(for: KeyPath<XCUIElement, V>, toEqual: V, timeout: TimeInterval) -> Bool { false }
    func tap() {}; func doubleTap() {}; func swipeUp() {}; func swipeDown() {}; func swipeLeft() {}; func swipeRight() {}
    func swipeUp(velocity: XCUIGestureVelocity) {}; func swipeDown(velocity: XCUIGestureVelocity) {}
    func press(forDuration: TimeInterval) {}; func press(forDuration: TimeInterval, thenDragTo: XCUIElement) {}; func press(forDuration: TimeInterval, thenDragTo: XCUIElement, withVelocity: XCUIGestureVelocity, thenHoldForDuration: TimeInterval) {}
    func typeText(_ t: String) {}; func adjust(toPickerWheelValue: String) {}; func adjust(toNormalizedSliderPosition: CGFloat) {}
    func coordinate(withNormalizedOffset: CGVector) -> XCUICoordinate { fatalError() }
    func screenshot() -> XCUIScreenshot { fatalError() }
}
@MainActor class XCUIApplication: XCUIElement {
    enum State { case unknown, notRunning, runningBackground, runningBackgroundSuspended, runningForeground }
    override init() {}; init(bundleIdentifier: String) {}
    var launchArguments: [String] = []; var launchEnvironment: [String: String] = [:]; var state: State { .unknown }
    func launch() {}; func activate() {}; func terminate() {}; func open(_ url: URL) {}
    func wait(for: State, timeout: TimeInterval) -> Bool { false }
    func performAccessibilityAudit() throws {}
}
@MainActor class XCUIScreen { static let main = XCUIScreen(); func screenshot() -> XCUIScreenshot { fatalError() } }
@MainActor class XCUISystem { func open(_ url: URL) {} }
@MainActor class XCUIDevice { @discardableResult func perform(_ s: Selector) -> AnyObject? { nil }; enum Button { case home }; enum Appearance { case dark, light, unspecified }; static let shared = XCUIDevice(); func press(_ b: Button) {}; var orientation = 0; var appearance = Appearance.light; var system: XCUISystem { fatalError() } }
class XCTAttachment { enum Lifetime { case keepAlways, deleteOnSuccess }; var name: String?; var lifetime = Lifetime.keepAlways; init(screenshot: XCUIScreenshot) {}; init(string: String) {}; init(image: Data) {} }
protocol XCTActivity { func add(_ a: XCTAttachment) }
class XCTContext { @MainActor static func runActivity<R>(named: String, block: (any XCTActivity) throws -> R) rethrows -> R { fatalError() } }
extension XCTestCase { func add(_ a: XCTAttachment) {} }
class NSPredicate { init(format: String, _ arguments: Any...) {} }
class XCTNSPredicateExpectation: XCTestExpectation { init(predicate: NSPredicate, object: Any?) { super.init(description: "") } }
struct XCUIKeyboardKey { var rawValue: String { "" }; static let delete = Self() }

// Running the app's actions.
struct IntentDefinitions: Sendable { init(bundleIdentifier: String) {}; var intents: Definitions { Definitions() }; struct Definitions: Sendable { subscript(_ name: String) -> AppIntentDefinition { AppIntentDefinition() } } }
struct AppIntentDefinition: Sendable { var makeIntent: Maker { Maker() }; @dynamicCallable struct Maker: Sendable { func dynamicallyCall(withKeywordArguments values: KeyValuePairs<String, Any>) -> AnyAppIntent { AnyAppIntent() } } }
struct AnyAppIntent { func run() async throws -> ResolvedIntentResult { ResolvedIntentResult() } }
struct ResolvedIntentResult {}

// Only a Mac has these.
struct Selector {}
func NSSelectorFromString(_ name: String) -> Selector { Selector() }
