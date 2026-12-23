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
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.page {
            case .routine: RoutineScreen()
            case .todo: TodoScreen()
            }
        }
        .transition(.opacity)
        .safeAreaInset(edge: .bottom, spacing: 0) { BottomBar() }
        .tint(Palette.tick)
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .newTask: TaskEditor(task: nil)
                case .editTask(let task): TaskEditor(task: task)
                case .routine: RoutineEditor()
                case .newTodo: TodoEditor(item: nil, list: nil)
                case .editTodo(let item): TodoEditor(item: item, list: nil)
                case .editList(let list): TodoEditor(item: nil, list: list)
                case .settings: SettingsView()
                }
            }
            .tint(Palette.tick)
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.problem ?? "")
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            model.tick()
            await model.refreshNotifications()
            while !Task.isCancelled {
                model.tick()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }
}

/// Sample data and a chosen screen for the interface tests. Never used in normal launches.
@MainActor
enum TestSupport {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-uiTest")
    private static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }
    /// Nil follows the phone.
    static var colorScheme: ColorScheme? { isOn && has("-dark") ? .dark : nil }
    static var page: AppModel.Page { has("-todo") ? .todo : .routine }
}
