import Foundation
import Observation
import UIKit

/// Makes the end of a rest felt, also when the phone is locked.
@MainActor protocol RestAlerting {
    func schedule(_ state: RestState, in seconds: TimeInterval)
    /// Called just before the end while the app is running.
    func aboutToEnd(_ state: RestState, in seconds: TimeInterval)
    func cancel()
    /// Returns once earlier calls have reached the system.
    func settle() async
}

extension RestAlerting {
    func aboutToEnd(_ state: RestState, in seconds: TimeInterval) {}
    func settle() async {}
}

/// Shows the countdown outside the app.
@MainActor protocol RestDisplaying {
    func show(_ state: RestState)
    func clear()
    /// Returns once earlier calls have reached the system.
    func settle() async
}

/// The rest between sets. It never touches the workout, so it can't get in the way of logging.
///
/// The current rest is kept in user defaults as a start and an end date. Nothing has to run in the background:
/// iOS holds the alert and the Lock Screen countdown, and the app reads the dates again when it opens.
@MainActor @Observable
final class RestTimer {
    static let shared = RestTimer(
        defaults: .standard,
        alerts: RestAlerts(notification: RestNotifications(), alarm: RestAlarm(), isInFront: { isAppInFront }),
        display: RestLiveActivity(), isInFront: { isAppInFront }, buzz: { RestHaptic.shared.play() })
    static var isAppInFront: Bool { UIApplication.shared.applicationState == .active }
    static let longest: TimeInterval = 3600
    /// "Rest done" disappears after this long.
    static let lingering: TimeInterval = 600

    private(set) var state: RestState?
    private(set) var isOver = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let alerts: RestAlerting
    @ObservationIgnored private let display: RestDisplaying
    @ObservationIgnored private let isInFront: () -> Bool
    /// Called when a rest runs out while the app is open. Otherwise iOS gives the alert.
    @ObservationIgnored private let buzz: () -> Void
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var ending: Task<Void, Never>?
    private static let key = "restState"

    init(defaults: UserDefaults, alerts: RestAlerting, display: RestDisplaying, isInFront: @escaping () -> Bool = { true },
         buzz: @escaping () -> Void = {}, now: @escaping () -> Date = { .now }) {
        (self.defaults, self.alerts, self.display) = (defaults, alerts, display)
        (self.isInFront, self.buzz, self.now) = (isInFront, buzz, now)
        state = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(RestState.self, from: $0) }
        // Nothing else yet: iOS can also launch the app in the background, for a Lock Screen button.
        isOver = state?.isOver(at: now()) ?? false
    }

    /// Starts a new rest, replacing any earlier one.
    func start(after setID: UUID, seconds: Int, exercise: String, detail: String) {
        guard seconds > 0 else { return skip() }
        let start = now()
        apply(RestState(setID: setID, exercise: exercise, detail: detail, startedAt: start,
                        endsAt: start.addingTimeInterval(min(TimeInterval(seconds), Self.longest))))
    }

    // MARK: Test

    private static let testID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    var isTesting: Bool { state?.setID == Self.testID }
    /// A short rest that belongs to no set, to check that alerts get through.
    func startTest() { start(after: Self.testID, seconds: 10, exercise: "Test", detail: "Your alerts work") }

    // MARK: Changes

    /// Adds or takes away time. Taking away more than is left ends the rest without an alert.
    func adjust(by seconds: Int) {
        guard var state, !state.isOver(at: now()) else { return }
        state.endsAt = min(state.endsAt.addingTimeInterval(TimeInterval(seconds)), now().addingTimeInterval(Self.longest))
        state.isOver(at: now()) ? skip() : apply(state)
    }

    /// Keeps the alert's text right when the next set is edited or changes during the rest.
    func updateNext(exercise: String, detail: String) {
        guard var state, !state.isOver(at: now()), (state.exercise, state.detail) != (exercise, detail) else { return }
        (state.exercise, state.detail) = (exercise, detail)
        apply(state)
    }

    /// Hands the current rest over after the alarm setting changes.
    func alertsChanged() {
        guard let state, !state.isOver(at: now()) else { return }
        alerts.schedule(state, in: state.endsAt.timeIntervalSince(now()))
    }

    func skip() {
        ending?.cancel()
        (state, isOver) = (nil, false)
        defaults.removeObject(forKey: Self.key)
        alerts.cancel()
        display.clear()
    }

    /// Unlogging or deleting a set takes its rest away too.
    func cancel(startedBy setID: UUID) {
        if state?.setID == setID { skip() }
    }

    /// Call when the app opens or comes back to the front. The Lock Screen keeps saying "Rest done" until then.
    func refresh() {
        guard let state else { return display.clear() }
        guard state.isOver(at: now()) else {
            isOver = false
            return watchForEnd(of: state)
        }
        if now().timeIntervalSince(state.endsAt) > Self.lingering { return skip() }
        // Opening the app is answer enough, so a ringing alarm stops too.
        alerts.cancel()
        if isTesting { return skip() }
        isOver = true
        display.clear()
    }

    func settle() async {
        await alerts.settle()
        await display.settle()
    }

    private func apply(_ new: RestState) {
        (state, isOver) = (new, false)
        defaults.set(try? JSONEncoder().encode(new), forKey: Self.key)
        let left = new.endsAt.timeIntervalSince(now())
        alerts.schedule(new, in: left)
        display.show(new)
        watchForEnd(of: new)
    }

    /// Only for the screen, while the app is open. The alert itself comes from iOS.
    private func watchForEnd(of state: RestState) {
        ending?.cancel()
        func left() -> TimeInterval { max(0, state.endsAt.timeIntervalSince(now())) }
        ending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, left() - 1)))
            guard !Task.isCancelled, let self, self.state == state else { return }
            // Already over means the app was asleep and iOS has given the alert.
            if left() > 0 { alerts.aboutToEnd(state, in: left()) }
            try? await Task.sleep(for: .seconds(left()))
            guard !Task.isCancelled, self.state == state else { return }
            isOver = state.isOver(at: now())
            // Coming back to the app much later shouldn't buzz.
            guard isOver, isInFront(), now().timeIntervalSince(state.endsAt) < 2 else { return }
            // You've seen it, so no second buzz later.
            alerts.cancel()
            buzz()
            if isTesting { skip() }
        }
    }
}
