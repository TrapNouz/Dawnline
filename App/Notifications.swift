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

    /// Once the app is open, the ones about the routine have been seen.
    static func clearAnswered() async { await clear([NotificationPlan.morningPrefix, NotificationPlan.runPrefix]) }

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
        // While the routine is on screen, its changes only make a sound. On the to-do page or under a sheet they would be missed.
        let isRun = notification.request.identifier.hasPrefix(NotificationPlan.runPrefix)
        let isSeen = isRun && Thread.isMainThread && MainActor.assumeIsolated { AppModel.shared.page == .routine && AppModel.shared.sheet == nil }
        completionHandler(isSeen ? [.sound] : [.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        Task { @MainActor in AppModel.shared.openNotification(id) }
        completionHandler()
    }
}
