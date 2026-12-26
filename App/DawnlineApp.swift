import EventKit
import SwiftUI
import UserNotifications
import DawnlineCore

@main
struct DawnlineApp: App {
    private let notifications = NotificationDelegate()
    @State private var model = AppModel.shared

    init() {
        UNUserNotificationCenter.current().delegate = notifications
        Notifications.addButtons()
        IslandPress.handle = { await AppModel.shared.press($0, on: $1) }
        if TestSupport.hasIsland { AppModel.shared.island = IslandKeeper() }
        // Ready before the first editor opens.
        Task.detached(priority: .utility) { IconCatalog.prepare() }
    }

    var body: some Scene {
        WindowGroup {
            RootView().environment(model).preferredColorScheme(model.nightScheme ?? TestSupport.colorScheme)
                .task {
                    guard let pack = TestSupport.packFile() else { return }
                    if TestSupport.opensPackLater {
                        while model.sheet == nil { try? await Task.sleep(for: .milliseconds(100)) }
                        try? await Task.sleep(for: .seconds(6))
                    }
                    model.openPack(pack)
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pageSpace
    @State private var width: CGFloat = 400
    /// A running routine brings its own land. The bar takes on its colours when this land comes, not before.
    @State private var standsOnRun = false

    var body: some View {
        @Bindable var model = model
        Group {
            if model.isLocked { Palette.page.ignoresSafeArea() } else if model.data.hasSeenIntro { screens.accessibilityHidden(model.openTask != nil) } else { IntroView() }
        }
        .transition(.opacity)
        .tint(Palette.tick)
        .overlay { QuestionLayer(question: model.question) }
        .showsCards($model.openTask)
        .overlay { FlightLayer(flights: model.trash.flights, bin: model.trash.bin) }
        .overlay { if model.showsDawn { DawnView().transition(.opacity) } }
        .animation(.easeInOut(duration: 0.5), value: model.showsDawn)
        .environment(\.pageSpace, pageSpace)
        .environment(\.corners, model.data.corners)
        .environment(\.glassTone, GlassTone(model.data.glass))
        .sheet(item: sheet(growing: false)) { page($0) }
        .fullScreenCover(item: sheet(growing: true)) { page($0) }
        .task(id: scenePhase) {
            if scenePhase == .active { await model.watchVault() } else if scenePhase == .background { model.closed() }
        }
        // A pack from another app, or one of Dawnline's events in Calendar.
        .onOpenURL { url in
            if url.isFileURL { return model.openPack(url) }
            guard let place = url.host(), url.scheme == "dawnline" else { return }
            model.open(place == "todo" ? .todo : place == "quick" ? .quick : .routine)
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged).receive(on: DispatchQueue.main)) { _ in
            model.storeChanged()
        }
        // Under an open sheet iOS can't show it, so the sheet does that then.
        .showsProblems(when: model.sheet == nil)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            model.tick()
            Task { await model.opened() }
            Task { await model.syncReminders() }
            Task { await model.refreshCalendar() }
            await model.refreshNotifications()
            while !Task.isCancelled {
                model.tick()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    /// What grows out of a button fills the screen: iOS lets a sheet that grows jump up when it is let go while being pulled down.
    /// With Reduce Motion nothing grows, and everything is a sheet.
    private func sheet(growing: Bool) -> Binding<AppModel.Sheet?> {
        Binding {
            model.sheet(growing: growing, reduceMotion: reduceMotion)
        } set: { if $0 == nil { model.sheetClosed(growing: growing, reduceMotion: reduceMotion) } }
    }

    private func page(_ sheet: AppModel.Sheet) -> some View {
        Group {
            switch sheet {
            case .newTask: TaskEditor(task: nil, routine: model.todaysRoutine.id)
            case .newRoutine: DayRoutineEditor(routine: nil, profile: model.todaysProfile.id)
            case .editRoutine(let routine): DayRoutineEditor(routine: routine, profile: routine.profile)
            case .editTask(let task): TaskEditor(task: task)
            case .profiles: NavigationStack { ProfileList().toolbar { ToolbarItem(placement: .confirmationAction) { DoneButton() } } }
            case .newTodo(let folder): TodoEditor(folderID: folder)
            case .editTodo(let item): TodoEditor(item: item)
            case .newList(let folder): TodoEditor(folderID: folder, makesList: true)
            case .editList(let list, let adds): TodoEditor(list: list, addsItem: adds)
            case .editFolder(let folder): TodoEditor(folder: folder)
            case .newQuick(let name): QuickEditor(name: name ?? "")
            case .editQuick(let task): QuickEditor(task: task)
            case .quickHistory: QuickHistoryPage()
            case .bin: BinSheet()
            case .preset(let preset):
                NavigationStack { PresetPage(preset: preset).toolbar { ToolbarItem(placement: .confirmationAction) { DoneButton() } } }
            case .pack(let opened): OpenedPackSheet(opened: opened)
            case .settings: SettingsView()
            case .startTime: NavigationStack { StartTimePage() }
            case .xp: XPPage()
            }
        }
        .tint(Palette.tick)
        .showsProblems(when: true)
        .environment(\.pageSpace, nil)
        .environment(\.corners, model.data.corners)
        .environment(\.glassTone, GlassTone(model.data.glass))
        .growsOutOf(sheet.id, in: reduceMotion || !sheet.hasOrigin ? nil : pageSpace)
    }

    /// What the page has behind the bar.
    private func barGround(isDawn: Bool) -> Color {
        switch model.page {
        case .todo where isDawn && model.hasTodos: model.barIsLit ? model.land(scheme).page : model.skyPage(scheme)
        case .todo where isDawn, .quick where isDawn: model.skyPage(scheme)
        case .todo, .quick: Palette.page
        // The veil lies only on the page.
        case .routine where isDawn && scheme == .dark && !model.isDark, .journey where isDawn && scheme == .dark && !model.isDark: DawnColors.softGround
        case .routine, .journey: Palette.ground(on: isDawn && model.isDark ? .night : .page)
        }
    }

    private func barScheme(isDawn: Bool) -> ColorScheme {
        guard isDawn else { return scheme }
        switch model.page {
        case .routine: return standsOnRun ? (model.isEveningRun || model.isLampRun(scheme) ? .dark : .light) : model.outside
        case .todo, .quick, .journey: return model.outside
        }
    }

    private func slide(_ page: AppModel.Page) -> AnyTransition { reduceMotion ? .opacity : AnyTransition(PageSlide(page: page, width: width)) }

    private var screens: some View {
        // Next to each other, like pages.
        ZStack {
            switch model.page {
            case .routine: RoutineScreen().transition(slide(.routine))
            case .todo: TodoScreen(start: model.todoScroll).transition(slide(.todo))
            case .quick: QuickScreen().transition(slide(.quick))
            case .journey: JourneyScreen().transition(slide(.journey))
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: model.isRunning, initial: true) { was, runs in
            guard was != runs, model.usesDawn(typeSize), !reduceMotion, !TestSupport.isCalm else { return standsOnRun = runs }
            let land = runs ? DawnMotion.landComes : DawnMotion.landGoes
            Task {
                try? await Task.sleep(for: .seconds(land.after))
                withAnimation(.smooth(duration: land.over)) { standsOnRun = model.isRunning }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            let isDawn = model.usesDawn(typeSize)
            // While a card is open, its strip of tasks lies here instead.
            BottomBar().opacity(model.openTask == nil ? 1 : 0).background {
                // The page fades out behind the bar, so that no half letters stick out beside it. A running routine has none there.
                if !(isDawn || model.usesInk(typeSize)) || model.page != .routine || !model.isRunning {
                    // In Ink no glass hides what is behind the symbols, so the page ends above them.
                    let ground = barGround(isDawn: isDawn), isInk = Appearance.shared.isInk
                    LinearGradient(stops: [.init(color: ground.opacity(0), location: 0), .init(color: ground.opacity(isInk ? 1 : 0.9), location: isInk ? 0.24 : 0.5), .init(color: ground, location: 1)], startPoint: .top, endPoint: .bottom)
                        .padding(.top, isInk ? -40 : -26)
                        .ignoresSafeArea(edges: .bottom)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
            // The bar has the colours of the ground it stands on.
            .environment(\.colorScheme, barScheme(isDawn: isDawn))
        }
        // A keyboard here belongs to a card on top. What is behind it stays as it is.
        .ignoresSafeArea(.keyboard)
    }
}

/// In Ink no page moves. A line runs over the screen, and behind it is the next one. This is what can be seen of a page.
private struct PageEdge: Shape {
    var part: Double
    /// It lies to the left of the other one, so that is where it is seen first and last.
    let isLeft: Bool
    var animatableData: Double {
        get { part }
        set { part = newValue }
    }

    func path(in rect: CGRect) -> Path {
        // The page goes on behind the clock and the tab bar, and a page that only slides must not be cut off beside itself.
        let far: CGFloat = 1000, edge = rect.width * CGFloat(part)
        if part >= 1 { return Path(rect.insetBy(dx: -far, dy: -far)) }
        return Path(CGRect(x: isLeft ? rect.minX - far : rect.maxX - edge, y: rect.minY - far, width: edge + far, height: rect.height + 2 * far))
    }
}

/// The line itself. At rest it lies beside the screen.
private struct PageLine: Shape {
    var part: Double
    let isLeft: Bool
    var animatableData: Double {
        get { part }
        set { part = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let way = (rect.width + 6) * CGFloat(part)
        return Path(CGRect(x: isLeft ? rect.minX - 3 + way : rect.maxX + 3 - way, y: rect.minY - 300, width: 1.6, height: rect.height + 600))
    }
}

/// Pages lie side by side, so a page comes and goes on the side where it lies, whichever one is next to it.
private struct PageSlide: Transition {
    let page: AppModel.Page
    let width: CGFloat

    func body(content: Content, phase: TransitionPhase) -> some View { content.modifier(PagePlace(page: page, width: width, phase: phase)) }

    private struct PagePlace: ViewModifier {
        @Environment(AppModel.self) private var model
        let page: AppModel.Page
        let width: CGFloat
        let phase: TransitionPhase

        func body(content: Content) -> some View {
            // Coming in, the other one is where we were. Going out, it is where we are now.
            let other = phase == .willAppear ? model.lastPage : model.page, isLeft = page.rawValue < other.rawValue, isInk = Appearance.shared.isInk
            content
                .offset(x: phase.isIdentity || isInk ? 0 : isLeft ? -width : width)
                .clipShape(PageEdge(part: phase.isIdentity || !isInk ? 1 : 0, isLeft: isLeft))
                .overlay { if isInk, phase != .didDisappear { PageLine(part: phase.isIdentity ? 1 : 0, isLeft: isLeft).fill(Palette.tick).allowsHitTesting(false).accessibilityHidden(true) } }
        }
    }
}

private extension View {
    func showsProblems(when isInFront: Bool) -> some View { modifier(ProblemAlert(isInFront: isInFront)) }
}

private struct ProblemAlert: ViewModifier {
    @Environment(AppModel.self) private var model
    let isInFront: Bool

    func body(content: Content) -> some View {
        content.alert("Something went wrong", isPresented: Binding(get: { isInFront && model.problem != nil }, set: { if !$0, isInFront { model.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.problem ?? "")
        }
    }
}

/// Sample data and a chosen screen for the interface tests. Never used in normal launches.
@MainActor
enum TestSupport {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-uiTest")
    /// Nothing moves by itself, so screenshots can be compared. "-motion" is for filming.
    static let isCalm = isOn && !has("-motion")
    /// Only the tests that look at the Dynamic Island put something there.
    static let hasIsland = !isOn || has("-island")
    /// Notifications stay off, except in the test that waits for one.
    static let isSilent = isOn && !has("-notify")
    private static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }
    /// Nil follows the phone.
    static var colorScheme: ColorScheme? { isOn && has("-dark") ? .dark : nil }
    /// The sky at a fixed hour, so that screenshots can be compared. "-hour 22" picks another one.
    static func skyTime(_ calendar: Calendar) -> Date? {
        guard isOn else { return nil }
        let arguments = ProcessInfo.processInfo.arguments
        let hour = arguments.firstIndex(of: "-hour").flatMap { arguments.dropFirst($0 + 1).first }.flatMap(Int.init) ?? 9
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: .now)
    }
    static var page: AppModel.Page { has("-todo") ? .todo : has("-quickPage") ? .quick : has("-journey") ? .journey : .routine }
    /// "-level 12" starts there, in the middle of the level.
    static var level: Int? {
        let arguments = ProcessInfo.processInfo.arguments
        return isOn ? arguments.firstIndex(of: "-level").flatMap { arguments.dropFirst($0 + 1).first }.flatMap(Int.init) : nil
    }
    /// The pack arrives while a page is open.
    static var opensPackLater: Bool { isOn && has("-later") }
}
