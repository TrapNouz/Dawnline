import EventKit
import SwiftUI
import UserNotifications

@main
struct DawnlineApp: App {
    private let notifications = NotificationDelegate()
    @State private var model = AppModel.shared

    init() { UNUserNotificationCenter.current().delegate = notifications }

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

    var body: some View {
        @Bindable var model = model
        Group {
            if model.data.hasSeenIntro { screens } else { IntroView() }
        }
        .transition(.opacity)
        .tint(Palette.tick)
        .overlay { FlightLayer(trash: model.trash) }
        .sheet(item: $model.sheet) { sheet in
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
                }
            }
            .tint(Palette.tick)
        }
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
            Task { await model.syncReminders() }
            Task { await model.refreshCalendar() }
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.problem ?? "")
        }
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

    private var screens: some View {
        Group {
            switch model.page {
            case .routine: RoutineScreen()
            case .todo: TodoScreen()
            }
        }
        .transition(.opacity)
        .safeAreaInset(edge: .bottom, spacing: 0) { BottomBar() }
    }
}

/// Sample data and a chosen screen for the interface tests. Never used in normal launches.
@MainActor
enum TestSupport {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-uiTest")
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
}
