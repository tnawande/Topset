import ActivityKit

/// Puts the countdown on the Lock Screen. If Live Activities are turned off this does nothing, and the alert still arrives.
@MainActor
final class RestLiveActivity: RestDisplaying {
    private var last: Task<Void, Never>?

    func show(_ state: RestState) {
        enqueue {
            // Marked stale at the end, which is when the Lock Screen changes to "Rest done".
            let content = ActivityContent(state: state, staleDate: state.endsAt)
            if let current = Activity<RestAttributes>.activities.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
                await current.update(content)
            } else if ActivityAuthorizationInfo().areActivitiesEnabled {
                _ = try? Activity.request(attributes: RestAttributes(), content: content)
            }
        }
    }

    func clear() {
        enqueue {
            for activity in Activity<RestAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func settle() async { await last?.value }

    /// One at a time and in order, so quick taps can't leave an old countdown behind.
    private func enqueue(_ work: @escaping @Sendable () async -> Void) {
        let before = last
        last = Task {
            await before?.value
            await work()
        }
    }
}
