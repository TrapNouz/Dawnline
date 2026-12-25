import UserNotifications
import DawnlineCore

enum Notifications {
    /// Asks once; later calls return the earlier answer without showing anything.
    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Whether one can be shown right now.
    static func isAllowed() async -> Bool {
        [.authorized, .provisional, .ephemeral].contains(await UNUserNotificationCenter.current().notificationSettings().authorizationStatus)
    }

    static func isBlocked() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Once the app is open, the ones about the routine, a tracked time and quick tasks have been seen.
    static func clearAnswered() async { await clear([NotificationPlan.morningPrefix, NotificationPlan.runPrefix, NotificationPlan.quickPrefix, NotificationPlan.trackPrefix]) }

    private static let quick = "quick"
    static let moreTime = "quick.more", isDone = "quick.done"

    /// The buttons under the notification of a quick task. They work without opening the app.
    static func addButtons() {
        let more = UNNotificationAction(identifier: moreTime, title: String(localized: "5 more minutes"), icon: UNNotificationActionIcon(systemImageName: "plus"))
        let done = UNNotificationAction(identifier: isDone, title: String(localized: "Done"), icon: UNNotificationActionIcon(systemImageName: "checkmark"))
        UNUserNotificationCenter.current().setNotificationCategories([UNNotificationCategory(identifier: quick, actions: [more, done], intentIdentifiers: [])])
    }

    private static func clear(_ prefixes: [String]) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.deliveredNotifications().map(\.request.identifier).filter { id in prefixes.contains { id.hasPrefix($0) } }
        if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
    }

    /// Only touches what is different, so there is never a moment in which nothing is waiting.
    /// Without an old plan, whatever iOS still has is compared by name, and everything is handed over again.
    static func replace(_ old: [PlannedNotification]?, with plan: [PlannedNotification]) async {
        let center = UNUserNotificationCenter.current()
        let known = if let old { old.map(\.id) } else { await center.pendingNotificationRequests().map(\.identifier) }
        let gone = Set(known).subtracting(plan.map(\.id))
        if !gone.isEmpty { center.removePendingNotificationRequests(withIdentifiers: Array(gone)) }
        let same = Dictionary((old ?? []).map { ($0.id, $0) }) { first, _ in first }
        for item in plan where same[item.id] != item {
            let trigger: UNCalendarNotificationTrigger
            switch item.trigger {
            case .at(let date):
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
                trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            case .weekly(let weekday, let hour, let minute):
                trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: minute, weekday: weekday), repeats: true)
            }
            // Without permission this fails, which is expected: the app shows that notifications are off.
            try? await center.add(UNNotificationRequest(identifier: item.id, content: content(of: item), trigger: trigger))
        }
    }

    /// Right now, whatever its trigger says. Unlike the planned ones, this tells when it could not be sent.
    static func send(_ item: PlannedNotification) async throws {
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: item.id, content: content(of: item), trigger: nil))
    }

    private static func content(of item: PlannedNotification) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.body
        content.sound = .default
        if item.id.hasPrefix(NotificationPlan.quickPrefix) { content.categoryIdentifier = quick }
        // Like Calendar's: a start time, a reminder or a forgotten pause should not wait for a summary or the end of a Focus.
        // iOS treats it as a normal one in a build that is signed without that permission.
        let isStep = item.id.hasPrefix(NotificationPlan.runPrefix) && !item.id.hasPrefix(NotificationPlan.pausedPrefix)
        content.interruptionLevel = isStep ? .active : .timeSensitive
        return content
    }
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // While the routine is on screen, its changes only make a sound. On another page or under a sheet they would be missed. The same goes for quick tasks.
        let id = notification.request.identifier
        let page: AppModel.Page? = id.hasPrefix(NotificationPlan.runPrefix) || id.hasPrefix(NotificationPlan.trackPrefix) ? .routine : id.hasPrefix(NotificationPlan.quickPrefix) ? .quick : nil
        let isSeen = page != nil && Thread.isMainThread && MainActor.assumeIsolated { AppModel.shared.page == page && AppModel.shared.sheet == nil }
        completionHandler(isSeen ? [.sound] : [.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier, button = response.actionIdentifier
        guard let task = NotificationPlan.quickTask(in: id), [Notifications.moreTime, Notifications.isDone].contains(button) else {
            Task { @MainActor in AppModel.shared.openNotification(id) }
            return completionHandler()
        }
        let finish = Finish(call: completionHandler)
        Task { @MainActor in
            await AppModel.shared.answerQuick(task, wantsMore: button == Notifications.moreTime)
            finish.call()
        }
    }

    /// iOS wants to hear when all is done, on the main thread, which is where it is called.
    private struct Finish: @unchecked Sendable { let call: () -> Void }
}
