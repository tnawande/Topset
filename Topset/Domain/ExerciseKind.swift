import Foundation

/// How an exercise is loaded. This decides what "weight" means and which direction is progress.
enum ExerciseKind: String, CaseIterable, Codable, Identifiable, Sendable {
    /// Total weight on the bar, stack or machine.
    case weighted
    /// Weight of one dumbbell or kettlebell.
    case dumbbell
    /// Your body plus optional added weight. Zero means bodyweight only.
    case bodyweight
    /// Assistance from a machine or band. Less is harder.
    case assisted
    /// Held or carried for seconds, with optional weight.
    case timed

    var id: String { rawValue }

    var label: String {
        switch self {
        case .weighted: "Weight"
        case .dumbbell: "Per hand"
        case .bodyweight: "Bodyweight"
        case .assisted: "Assisted"
        case .timed: "Timed"
        }
    }

    var explanation: String {
        switch self {
        case .weighted: "Log the total weight."
        case .dumbbell: "Log the weight of one dumbbell."
        case .bodyweight: "Log reps, plus any weight you add."
        case .assisted: "Log the assistance. Less assistance is progress."
        case .timed: "Log seconds, plus any weight you hold."
        }
    }

    var weightLabel: String {
        switch self {
        case .weighted: "Weight (lb)"
        case .dumbbell: "Each hand (lb)"
        case .bodyweight, .timed: "Added (lb)"
        case .assisted: "Assistance (lb)"
        }
    }

    var amountLabel: String { self == .timed ? "Seconds" : "Reps" }
    /// True when a set makes sense with no weight entered.
    var allowsZeroWeight: Bool { self != .weighted && self != .dumbbell }
    var amountStep: Int { self == .timed ? 5 : 1 }
}
