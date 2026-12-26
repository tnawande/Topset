import Foundation
import Observation
import UIKit

/// The current moment, for "Today", "Yesterday" and "This week". It moves on when the day or the time zone changes
/// and when the app comes back to the front, so a label never stays on yesterday's answer.
@MainActor @Observable
final class DayClock {
    static let shared = DayClock()
    private(set) var now = Date.now

    init() {
        // Posted at midnight, on arriving in a new time zone, and when the clock is changed.
        NotificationCenter.default.addObserver(forName: UIApplication.significantTimeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() { now = .now }
}
