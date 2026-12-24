import Foundation
import SwiftData

@Model
final class Exercise {
    /// Stable identifier: the dataset's id, or "custom-<uuid>".
    @Attribute(.unique) var key: String = ""
    var name: String = ""
    var equipment: String = "other"
    var category: String = "strength"
    var instructions: [String] = []
    var imageNames: [String] = []
    var primaryRaw: [String] = []
    var secondaryRaw: [String] = []
    var kindRaw: String = ExerciseKind.weighted.rawValue

    /// Rep range, or seconds for timed exercises.
    var low: Int = 8
    var high: Int = 12
    /// Smallest jump available, in lb. Zero means progress by reps or seconds only.
    var increment: Double = 5
    var restSeconds: Int = 120

    var isFavourite: Bool = false
    var isCustom: Bool = false
    /// Deleted custom exercises are hidden, so past workouts keep working.
    var isHidden: Bool = false
    var notes: String = ""

    init(key: String, name: String) {
        self.key = key
        self.name = name
    }

    var kind: ExerciseKind {
        get { ExerciseKind(rawValue: kindRaw) ?? .weighted }
        set { kindRaw = newValue.rawValue }
    }
    var primary: [Muscle] {
        get { primaryRaw.compactMap(Muscle.init) }
        set { primaryRaw = newValue.map(\.rawValue) }
    }
    var secondary: [Muscle] {
        get { secondaryRaw.compactMap(Muscle.init) }
        set { secondaryRaw = newValue.map(\.rawValue) }
    }
    var rangeText: String { kind == .timed ? "\(low)–\(high)s" : "\(low)–\(high) reps" }
}
