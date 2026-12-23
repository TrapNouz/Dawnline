import UserNotifications
import DawnlineCore

enum Notifications {
    /// Asks once; later calls return the earlier answer without showing anything.
    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func isBlocked() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Once the app is open, the ones that asked for it are done.
    static func clearAnswered() async { await clear([NotificationPlan.morningPrefix, NotificationPlan.pausedPrefix]) }

    private static func clear(_ prefixes: [String]) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.deliveredNotifications().map(\.request.identifier).filter { id in prefixes.contains { id.hasPrefix($0) } }
        if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
    }

    static func replace(with plan: [PlannedNotification]) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for item in plan {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            // Like Calendar's: a start time, a reminder or a forgotten pause should not wait for a summary or the end of a Focus.
            // iOS treats it as a normal one in a build that is signed without that permission.
            let isStep = item.id.hasPrefix(NotificationPlan.runPrefix) && !item.id.hasPrefix(NotificationPlan.pausedPrefix)
            content.interruptionLevel = isStep ? .active : .timeSensitive
            let trigger: UNCalendarNotificationTrigger
            switch item.trigger {
            case .at(let date):
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
                trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            case .weekly(let weekday, let hour, let minute):
                trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: minute, weekday: weekday), repeats: true)
            }
            // Without permission this fails, which is expected: the app shows that notifications are off.
            try? await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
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
