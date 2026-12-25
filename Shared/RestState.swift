import ActivityKit
import Foundation

/// One rest period. Only dates are stored, never a running count, so it stays right however long the app is closed.
struct RestState: Codable, Hashable, Sendable {
    /// The set that started this rest.
    var setID: UUID
    /// What comes next, for the alert and the Lock Screen.
    var exercise: String
    var detail: String
    var startedAt: Date
    var endsAt: Date

    /// Whole seconds left. The small tolerance stops 1:30 from flashing up as 1:31.
    func remaining(at date: Date) -> Int { max(0, Int((endsAt.timeIntervalSince(date) - 0.05).rounded(.up))) }
    func isOver(at date: Date) -> Bool { date >= endsAt }
    /// How much of the rest is left, from 1 down to 0.
    func fractionLeft(at date: Date) -> Double {
        let total = endsAt.timeIntervalSince(startedAt)
        return total > 0 ? min(1, max(0, endsAt.timeIntervalSince(date) / total)) : 0
    }
}

/// The Lock Screen countdown. iOS counts down by itself from the dates in `RestState`.
struct RestAttributes: ActivityAttributes {
    typealias ContentState = RestState
}
