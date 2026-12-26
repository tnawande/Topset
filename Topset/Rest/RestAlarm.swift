import AlarmKit
import SwiftUI

/// A system alarm for the end of a rest. It sounds through a Focus and silent mode, which notifications can't do
/// without a paid developer account.
@MainActor protocol RestAlarming {
    /// The setting is on and iOS allows it.
    var isReady: Bool { get }
    /// Replaces any earlier alarm. False if iOS refused.
    func set(_ state: RestState) async -> Bool
    func clear()
}

@MainActor
final class RestAlarm: RestAlarming {
    nonisolated static let setting = "restAlarm"
    static var isWanted: Bool { UserDefaults.standard.bool(forKey: setting) }

    static var isSupported: Bool {
        if #available(iOS 26.1, *) { true } else { false }
    }
    static var isAllowed: Bool {
        guard #available(iOS 26.1, *) else { return false }
        return AlarmManager.shared.authorizationState == .authorized
    }

    /// Asks once. After that iOS remembers the answer.
    static func requestPermission() async -> Bool {
        guard #available(iOS 26.1, *) else { return false }
        return (try? await AlarmManager.shared.requestAuthorization()) == .authorized
    }

    var isReady: Bool { Self.isWanted && Self.isAllowed }

    func set(_ state: RestState) async -> Bool {
        clear()
        guard #available(iOS 26.1, *), state.endsAt > .now else { return false }
        let alert = AlarmPresentation.Alert(title: "Rest done: \(state.exercise)")
        let attributes = AlarmAttributes<RestAlarmInfo>(presentation: AlarmPresentation(alert: alert), tintColor: .plate)
        // A fixed time, not a countdown: the Lock Screen already has Topset's own.
        let alarm = try? await AlarmManager.shared.schedule(id: UUID(), configuration: .alarm(schedule: .fixed(state.endsAt), attributes: attributes))
        return alarm != nil
    }

    /// Also stops one that is ringing.
    func clear() {
        guard #available(iOS 26.1, *) else { return }
        for alarm in (try? AlarmManager.shared.alarms) ?? [] {
            if alarm.state == .alerting { try? AlarmManager.shared.stop(id: alarm.id) }
            try? AlarmManager.shared.cancel(id: alarm.id)
        }
    }
}

@available(iOS 26.0, *)
nonisolated struct RestAlarmInfo: AlarmMetadata {}

/// Picks how a rest ends: a notification, or an alarm if you turned that on.
@MainActor
final class RestAlerts: RestAlerting {
    private let notification: RestAlerting
    private let alarm: RestAlarming
    private let isInFront: () -> Bool
    private var last: Task<Void, Never>?

    init(notification: RestAlerting, alarm: RestAlarming, isInFront: @escaping () -> Bool) {
        (self.notification, self.alarm, self.isInFront) = (notification, alarm, isInFront)
    }

    func schedule(_ state: RestState, in seconds: TimeInterval) {
        guard alarm.isReady else {
            enqueue { [alarm] in alarm.clear() }
            return notification.schedule(state, in: seconds)
        }
        notification.cancel()
        enqueue { [alarm, notification] in
            // If iOS turns the alarm down, the normal alert still comes.
            if await !alarm.set(state) { notification.schedule(state, in: max(0.1, state.endsAt.timeIntervalSinceNow)) }
        }
    }

    /// With Topset on screen a full alarm would only be in the way, so it becomes the normal sound.
    func aboutToEnd(_ state: RestState, in seconds: TimeInterval) {
        guard alarm.isReady, isInFront() else { return }
        enqueue { [alarm] in alarm.clear() }
        notification.schedule(state, in: seconds)
    }

    func cancel() {
        notification.cancel()
        enqueue { [alarm] in alarm.clear() }
    }

    func settle() async { await last?.value }

    /// One at a time and in order, so a quick Skip can't be overtaken by the alarm it should cancel.
    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let before = last
        last = Task {
            await before?.value
            await work()
        }
    }
}
