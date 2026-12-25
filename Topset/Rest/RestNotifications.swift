import UserNotifications

/// The end-of-rest alert. iOS holds it, so it arrives when Topset is closed or the phone is locked.
@MainActor
final class RestNotifications: RestAlerting {
    private static let id = "rest"

    func schedule(_ state: RestState, in seconds: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = "Rest done"
        content.body = [state.exercise, state.detail].filter { !$0.isEmpty }.joined(separator: "\n")
        content.sound = .default
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [Self.id])
        // Adding with the same identifier replaces the earlier alert.
        center.add(UNNotificationRequest(identifier: Self.id, content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(0.1, seconds), repeats: false)))
    }

    func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.id])
        center.removeDeliveredNotifications(withIdentifiers: [Self.id])
    }

    static func clearDelivered() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }

    /// Asks once. After that iOS remembers the answer and this returns straight away.
    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func areOff() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .denied || (settings.authorizationStatus == .authorized && settings.soundSetting == .disabled)
    }
}

/// With Topset open, the alert only makes its sound. A banner would cover the workout.
final class ForegroundAlerts: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = ForegroundAlerts()
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.sound] }
}
