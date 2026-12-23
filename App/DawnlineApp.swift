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
        // Ready before the first editor opens.
        Task.detached(priority: .utility) { IconCatalog.prepare() }
    }

    var body: some Scene {
        WindowGroup {
            RootView().environment(model).preferredColorScheme(TestSupport.colorScheme)
                .task { if let pack = TestSupport.packFile() { model.openPack(pack) } }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pageSpace

    var body: some View {
        @Bindable var model = model
        Group {
            if model.isLocked { Palette.page.ignoresSafeArea() } else if model.data.hasSeenIntro { screens } else { IntroView() }
        }
        .transition(.opacity)
        .tint(Palette.tick)
        .overlay { FlightLayer(trash: model.trash) }
        .environment(\.pageSpace, pageSpace)
        .sheet(item: page(asCover: false)) { page($0) }
        .fullScreenCover(item: page(asCover: true)) { page($0) }
        .task(id: scenePhase) {
            if scenePhase == .active { await model.watchVault() } else if scenePhase == .background { model.closed() }
        }
        // A pack from another app, or one of Dawnline's events in Calendar.
        .onOpenURL { url in
            if url.isFileURL { return model.openPack(url) }
            guard let place = url.host(), url.scheme == "dawnline" else { return }
            model.open(place == "todo" ? .todo : .routine)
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

    private func page(asCover: Bool) -> Binding<AppModel.Sheet?> {
        Binding {
            guard let sheet = model.sheet else { return nil }
            return (TestSupport.way == "cover" && sheet.hasOrigin) == asCover ? sheet : nil
        } set: { if $0 == nil { model.sheet = nil } }
    }

    private func page(_ sheet: AppModel.Sheet) -> some View {
        Group {
            switch sheet {
            case .newTask: TaskEditor(task: nil, profile: model.todaysProfile.id)
            case .editTask(let task): TaskEditor(task: task)
            case .routine: RoutineEditor()
            case .profiles: NavigationStack { ProfileList().toolbar { ToolbarItem(placement: .confirmationAction) { DoneButton() } } }
            case .newTodo(let folder): TodoEditor(folderID: folder)
            case .editTodo(let item): TodoEditor(item: item)
            case .editList(let list): TodoEditor(list: list)
            case .editFolder(let folder): TodoEditor(folder: folder)
            case .bin: BinSheet()
            case .preset(let preset):
                NavigationStack { PresetPage(preset: preset).toolbar { ToolbarItem(placement: .confirmationAction) { DoneButton() } } }
            case .pack(let opened): OpenedPackSheet(opened: opened)
            case .settings: SettingsView()
            case .startTime: NavigationStack { StartTimePage() }
            }
        }
        .tint(Palette.tick)
        .showsProblems(when: true)
        .environment(\.pageSpace, nil)
        .growsOutOf(sheet.id, in: reduceMotion || !sheet.hasOrigin || TestSupport.way == "sheet" ? nil : pageSpace)
        .modifier(PageWay())
    }

    private var screens: some View {
        // Next to each other, like pages.
        ZStack {
            switch model.page {
            case .routine: RoutineScreen().transition(reduceMotion ? .opacity : .move(edge: .leading))
            case .todo: TodoScreen(start: model.todoScroll).transition(reduceMotion ? .opacity : .move(edge: .trailing))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { BottomBar() }
    }
}

private struct PageWay: ViewModifier {
    func body(content: Content) -> some View {
        switch TestSupport.way {
        case "large": content.presentationDetents([.large])
        case "paint": content.presentationBackground(Palette.page)
        default: content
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
    static var page: AppModel.Page { has("-todo") ? .todo : .routine }
    /// For comparing ways to let a page grow out of its button. Goes away once one is chosen.
    static let way: String = {
        let arguments = ProcessInfo.processInfo.arguments
        return isOn ? arguments.firstIndex(of: "-way").flatMap { arguments.dropFirst($0 + 1).first } ?? "" : ""
    }()
}
