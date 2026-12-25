// Stand-ins for the parts of the app and of Apple's frameworks that the check leaves out. Names and types only.
import SwiftUI
import DawnlineCore
extension String { init(localized s: String) { self = s } }
extension ClockReading { static var now: ClockReading { ClockReading(date: Date(), uptime: 0, boot: nil) } }
enum Notifications { static func addButtons() {}; static func ask() async -> Bool { false }; static func isBlocked() async -> Bool { false }; static func clearAnswered() async {}; static func replace(_ old: [PlannedNotification]?, with plan: [PlannedNotification]) async {}
    static func isAllowed() async -> Bool { false }; static func send(_ item: PlannedNotification) async throws {} }
actor AppleCalendar: EventSource { func hasAccess() -> Bool { false }; func askForAccess() async -> Bool { false }; func calendars() -> [CalendarInfo] { [] }; func events(in days: DateInterval, hiding hidden: Set<String>) -> [DayEvent] { [] }
    func write(_ events: [OwnEvent], to id: String?, within days: DateInterval) throws -> String? { nil }; func removeOwn(_ id: String, within days: DateInterval) throws {} }
actor AppleReminders: ReminderSource { func hasAccess() -> Bool { false }; func askForAccess() async -> Bool { false }; func lists() -> [ReminderListInfo] { [] }; func reminders(hiding lists: Set<String>, known: [String]) async -> [RemoteReminder]? { nil }; func apply(_ change: ReminderChange) throws {} }
actor VaultFiles { enum Choice: Equatable, Sendable { case vault(VaultLink), unsure, several }; struct Contents: Sendable { var notes: VaultSync.Notes; var link: VaultLink }
    func examine(_ folder: URL, evenIfUnsure: Bool) throws -> Choice { .unsure }; func read(_ link: VaultLink) async throws -> Contents { fatalError() }; func write(_ new: VaultSync.Notes, replacing old: VaultSync.Notes, in link: VaultLink) async throws -> Bool { false } }
extension URL { static var applicationSupportDirectory: URL { URL(fileURLWithPath: "/") } }
final class NotificationDelegate {}
final class UNUserNotificationCenter: @unchecked Sendable { static func current() -> UNUserNotificationCenter { fatalError() }; var delegate: NotificationDelegate? }
struct FakePublisher { func receive(on q: DispatchQueue) -> FakePublisher { self } }
extension NotificationCenter { func publisher(for n: Notification.Name) -> FakePublisher { FakePublisher() } }
extension Notification.Name { static let EKEventStoreChanged = Notification.Name("x") }
extension View { func onReceive(_ p: FakePublisher, perform: @escaping (Int) -> Void) -> some View { EmptyView() } }
extension Array { var withoutActuallyArray: CFArray { CFArray() } }
extension URL { func startAccessingSecurityScopedResource() -> Bool { false }; func stopAccessingSecurityScopedResource() {} }
final class NSFileCoordinator { init(filePresenter: Int?) {}; init() {}; struct ReadingOptions { static let withoutChanges = Self() }; func coordinate(readingItemAt: URL, options: [ReadingOptions], error: UnsafeMutablePointer<NSError?>?, byAccessor: (URL) -> Void) {}; func coordinate(readingItemAt: URL, error: UnsafeMutablePointer<NSError?>?, byAccessor: (URL) -> Void) {} }
extension URL { static var documentsDirectory: URL { URL(fileURLWithPath: "/") }; static var temporaryDirectory: URL { URL(fileURLWithPath: "/") } }
struct ShortcutsLink: View { init() {}; init(action: @escaping () -> Void) {}; var body: some View { EmptyView() } }
enum ShortcutsLinkStyle { case automatic }
extension View { func shortcutsLinkStyle(_ s: ShortcutsLinkStyle) -> some View { EmptyView() } }
// Shortcuts and steps. The closure of a long task is taken as it is in the real one, which is what finds mistakes with threads.
struct LocalizedStringResource: ExpressibleByStringInterpolation, Sendable { init(stringLiteral value: String) {} }
protocol CustomLocalizedStringResourceConvertible { var localizedStringResource: LocalizedStringResource { get } }
struct IntentDescription: ExpressibleByStringInterpolation, Sendable { init(stringLiteral value: String) {}; init(_ text: LocalizedStringResource) {} }
struct IntentModes: OptionSet, Sendable { let rawValue: Int; static let background = IntentModes(rawValue: 1), foreground = IntentModes(rawValue: 2) }
protocol IntentResult: Sendable {}
struct EmptyResult: IntentResult {}
extension IntentResult where Self == EmptyResult { static func result() -> EmptyResult { EmptyResult() } }
protocol AppIntent: Sendable { associatedtype Outcome: IntentResult; static var title: LocalizedStringResource { get }; init(); func perform() async throws -> Outcome }
@propertyWrapper final class IntentParameter<Value>: @unchecked Sendable { var wrappedValue: Value { get { fatalError() } set {} }; var projectedValue: IntentParameter<Value> { self }; init(title: LocalizedStringResource) {}; init(title: LocalizedStringResource, default value: Value, inclusiveRange: (Value, Value)) {} }
protocol ParameterSummary {}
struct IntentParameterSummary<Intent>: ParameterSummary { struct Words: ExpressibleByStringInterpolation { struct Parts: StringInterpolationProtocol { init(literalCapacity: Int, interpolationCount: Int) {}; mutating func appendLiteral(_ s: String) {}; mutating func appendInterpolation<V>(_ path: KeyPath<Intent, IntentParameter<V>>) {} }
    init(stringLiteral value: String) {}; init(stringInterpolation: Parts) {} }; init(_ words: Words) {} }
extension AppIntent { typealias Parameter = IntentParameter; typealias Summary = IntentParameterSummary<Self> }
protocol LongRunningIntent: AppIntent { var progress: Progress { get } }
extension LongRunningIntent { var progress: Progress { fatalError() }; @discardableResult func performBackgroundTask<T>(operation: @escaping () async throws -> T) async throws -> T { try await operation() } }
extension Progress { var localizedDescription: String! { get { "" } set {} }; var localizedAdditionalDescription: String! { get { "" } set {} } }
struct AppShortcutPhrase<I>: ExpressibleByStringInterpolation { enum Token { case applicationName }; struct Parts: StringInterpolationProtocol { init(literalCapacity: Int, interpolationCount: Int) {}; mutating func appendLiteral(_ s: String) {}; mutating func appendInterpolation(_ token: Token) {} }; init(stringLiteral value: String) {}; init(stringInterpolation: Parts) {} }
struct AppShortcut { init<I: AppIntent>(intent: I, phrases: [AppShortcutPhrase<I>], shortTitle: LocalizedStringResource, systemImageName: String) {} }
@resultBuilder enum AppShortcutsBuilder { static func buildBlock(_ all: AppShortcut...) -> [AppShortcut] { all } }
protocol AppShortcutsProvider { @AppShortcutsBuilder static var appShortcuts: [AppShortcut] { get } }
protocol LiveActivityIntent: AppIntent {}
// Live Activities. An activity must not go from one thread to another, as in the real one.
protocol ActivityAttributes: Codable { associatedtype ContentState: Codable, Hashable }
struct ActivityContent<State: Codable & Hashable> { let state: State; init(state: State, staleDate: Date?, relevanceScore: Double = 0) { self.state = state } }
extension ActivityContent: Sendable where State: Sendable {}
struct ActivityUIDismissalPolicy: Sendable { static let immediate = Self(), `default` = Self(); static func after(_ d: Date) -> Self { Self() } }
enum ActivityState: Sendable { case active, pending, stale, ended, dismissed }
struct PushType {}
final class Activity<A: ActivityAttributes>: Identifiable { let id = ""; var activityState: ActivityState { .active }; static var activities: [Activity<A>] { [] }
    static func request(attributes: A, content: ActivityContent<A.ContentState>, pushType: PushType? = nil) throws -> Activity<A> { fatalError() }
    func update(_ c: ActivityContent<A.ContentState>) async {}; func end(_ c: ActivityContent<A.ContentState>?, dismissalPolicy: ActivityUIDismissalPolicy = .default) async {} }
final class ActivityAuthorizationInfo { init() {}; var areActivitiesEnabled: Bool { true } }
@MainActor protocol WidgetConfiguration {}
@MainActor protocol Widget { associatedtype Body: WidgetConfiguration; init(); @MainActor var body: Body { get } }
@MainActor protocol WidgetBundle { associatedtype Body; init(); @MainActor var body: Body { get } }
struct ActivityViewContext<A: ActivityAttributes> { let state: A.ContentState; let attributes: A; let isStale: Bool }
struct ActivityConfiguration<A: ActivityAttributes>: WidgetConfiguration { init<V: View>(for: A.Type, @ViewBuilder content: @escaping (ActivityViewContext<A>) -> V, dynamicIsland: @escaping (ActivityViewContext<A>) -> DynamicIsland) {} }
struct DynamicIslandExpandedRegionPosition { static let leading = Self(), trailing = Self(), center = Self(), bottom = Self() }
struct DynamicIslandExpandedRegion<C: View> { init(_ p: DynamicIslandExpandedRegionPosition, priority: Double = 0, @ViewBuilder content: () -> C) {} }
@resultBuilder enum IslandRegions { static func buildBlock<A, B, C, D>(_ a: DynamicIslandExpandedRegion<A>, _ b: DynamicIslandExpandedRegion<B>, _ c: DynamicIslandExpandedRegion<C>, _ d: DynamicIslandExpandedRegion<D>) -> Int { 0 } }
@MainActor struct DynamicIsland { init<L: View, T: View, M: View>(@IslandRegions expanded: @escaping () -> Int, @ViewBuilder compactLeading: @escaping () -> L, @ViewBuilder compactTrailing: @escaping () -> T, @ViewBuilder minimal: @escaping () -> M) {}
    func widgetURL(_ u: URL?) -> Self { self }; func keylineTint(_ c: Color?) -> Self { self } }
extension View { func activityBackgroundTint(_ c: Color?) -> some View { EmptyView() }; func activitySystemActionForegroundColor(_ c: Color?) -> some View { EmptyView() }; func widgetURL(_ u: URL?) -> some View { EmptyView() } }
extension Text { init(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) { self.init("") } }
extension Button { init<I: AppIntent>(intent: I, @ViewBuilder label: () -> L) { fatalError() } }
enum CMAuthorizationStatus { case notDetermined, restricted, denied, authorized }
final class CMPedometerData { var numberOfSteps: NSNumber { 0 } }
final class CMPedometer { static func isStepCountingAvailable() -> Bool { false }; static func authorizationStatus() -> CMAuthorizationStatus { .denied }; func queryPedometerData(from: Date, to: Date, withHandler: @escaping (CMPedometerData?, (any Error)?) -> Void) {} }

// The microphone, and the ear of iOS.
final class AVAudioApplication: @unchecked Sendable { enum Permission { case granted, denied, undetermined }; static let shared = AVAudioApplication(); var recordPermission: Permission { .denied }; static func requestRecordPermission() async -> Bool { false } }
final class AVAudioSession: @unchecked Sendable { static func sharedInstance() -> AVAudioSession { fatalError() }; static let interruptionNotification = Notification.Name("x"), mediaServicesWereResetNotification = Notification.Name("y"); var isInputAvailable: Bool { true }
    enum InterruptionType: UInt { case ended, began }; struct Category { static let playAndRecord = Category() }; struct CategoryOptions: OptionSet { let rawValue: Int; static let mixWithOthers = Self(rawValue: 1), defaultToSpeaker = Self(rawValue: 2), allowBluetoothA2DP = Self(rawValue: 4) }
    struct SetActiveOptions: OptionSet { let rawValue: Int; static let notifyOthersOnDeactivation = Self(rawValue: 1) }
    func setCategory(_ c: Category, options: CategoryOptions) throws {}; func setActive(_ on: Bool, options: SetActiveOptions = []) throws {}; func setAllowHapticsAndSystemSoundsDuringRecording(_ on: Bool) throws {} }
let AVAudioSessionInterruptionTypeKey = "x"
extension Notification.Name { static let AVAudioEngineConfigurationChange = Notification.Name("x") }
typealias AVAudioFramePosition = Int64
final class AVAudioFormat: Equatable { static func == (a: AVAudioFormat, b: AVAudioFormat) -> Bool { true }; var sampleRate: Double { 0 }; var channelCount: UInt32 { 0 } }
func openMicrophone(_ engine: AVAudioEngine, _ take: @escaping (AVAudioPCMBuffer, AVAudioTime) -> Void) -> Bool { true }
func closeMicrophone(_ engine: AVAudioEngine) {}
final class AVAudioPCMBuffer { let format = AVAudioFormat(); var frameLength: UInt32 { 0 }; var floatChannelData: UnsafePointer<UnsafeMutablePointer<Float>>? { nil } }
final class AVAudioTime { var sampleTime: Int64 { 0 } }
final class AVAudioInputNode { func outputFormat(forBus: Int) -> AVAudioFormat { AVAudioFormat() }; func installTap(onBus: Int, bufferSize: UInt32, format: AVAudioFormat?, block: @escaping (AVAudioPCMBuffer, AVAudioTime) -> Void) {}; func removeTap(onBus: Int) {} }
final class AVAudioEngine { var inputNode: AVAudioInputNode { AVAudioInputNode() }; var isRunning: Bool { false }; func prepare() {}; func start() throws {}; func stop() {} }
struct CMTime { init(seconds: Double, preferredTimescale: Int32) {} }
protocol SNRequest {}
protocol SNResult {}
protocol SNResultsObserving { func request(_ request: any SNRequest, didProduce result: any SNResult) }
struct SNClassifierIdentifier { static let version1 = Self() }
final class SNClassifySoundRequest: SNRequest { init(classifierIdentifier: SNClassifierIdentifier) throws {}; var windowDuration = CMTime(seconds: 1, preferredTimescale: 1); var overlapFactor = 0.5 }
struct SNClassification { var identifier: String; var confidence: Double }
final class SNClassificationResult: SNResult { var classifications: [SNClassification] { [] } }
final class SNAudioStreamAnalyzer { init(format: AVAudioFormat) {}; func add(_ request: any SNRequest, withObserver: any SNResultsObserving) throws {}; func analyze(_ buffer: AVAudioPCMBuffer, atAudioFramePosition: Int64) {}; func removeAllRequests() {} }
