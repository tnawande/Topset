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
    /// What the empty bar or machine weighs. Nil until you set it: `usualBar` then decides.
    var startingWeight: Double?
    /// Whether it takes plates. Nil until you choose.
    var plateLoaded: Bool?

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

    /// The starting weight assumed until you set your own: 45 for a barbell, 35 for a Smith machine. Nil if it takes no plates.
    static func usualBar(name: String, equipment: String) -> Double? {
        isSmith(name) ? 35 : equipment == "barbell" ? 45 : nil
    }
    private static func isSmith(_ name: String) -> Bool { name.localizedCaseInsensitiveContains("smith") }

    /// Set for plate-loaded lifts only.
    var bar: PlateMath.Bar? {
        let usual = Self.usualBar(name: name, equipment: equipment)
        guard kind == .weighted, plateLoaded ?? (usual != nil) else { return nil }
        let isBar = Self.isSmith(name) || equipment == "barbell" || equipment == "e-z curl bar"
        return .init(weight: startingWeight ?? usual ?? 0, noun: isBar ? "bar" : "machine")
    }
    var rangeText: String { kind == .timed ? "\(low)–\(high)s" : "\(low)–\(high) reps" }
}
