import UIKit
import UserNotifications

/// The end-of-rest alert: vibration only. iOS holds it, so it arrives when Topset is closed or the phone is locked.
///
/// iOS has no "vibrate" option for apps. It vibrates whenever an alert has a sound, so the sound here is a silent file.
/// One alert is one short buzz and its strength can't be changed, so each time it buzzes twice.
@MainActor
final class RestNotifications: RestAlerting {
    /// Seconds after the end: a double buzz, then another if you haven't opened Topset by then.
    nonisolated static let buzzes: [TimeInterval] = [0, 2, 8, 10]
    nonisolated static let silence = "silence.caf"
    private nonisolated static let ids = buzzes.indices.map { $0 == 0 ? "rest" : "rest-\($0)" }

    nonisolated static func requests(for state: RestState, in seconds: TimeInterval) -> [UNNotificationRequest] {
        zip(ids, buzzes).map { id, delay in
            let content = UNMutableNotificationContent()
            content.title = "Rest done"
            content.body = [state.exercise, state.detail].filter { !$0.isEmpty }.joined(separator: "\n")
            content.sound = UNNotificationSound(named: UNNotificationSoundName(silence))
            // Keeps them together as one stack.
            content.threadIdentifier = "rest"
            return UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(0.1, seconds + delay), repeats: false))
        }
    }

    func schedule(_ state: RestState, in seconds: TimeInterval) {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: Self.ids)
        // Adding with the same identifier replaces the earlier alert.
        for request in Self.requests(for: state, in: seconds) { center.add(request) }
    }

    func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: Self.ids)
        center.removeDeliveredNotifications(withIdentifiers: Self.ids)
    }

    static func clearDelivered() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// Asks once. After that iOS remembers the answer and this returns straight away.
    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }
}

/// With Topset open the alert shows nothing. The screen says it, and `RestHaptic` makes it felt.
final class ForegroundAlerts: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = ForegroundAlerts()
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        // Not in front, for example, with Control Center pulled down.
        await RestTimer.isAppInFront ? [] : [.banner, .list, .sound]
    }
}
