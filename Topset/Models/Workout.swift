import Foundation
import SwiftData

/// A workout. `endedAt == nil` means it is in progress; it is on disk from the first second.
@Model
final class Workout {
    var uuid: UUID = UUID()
    var name: String = ""
    var templateID: UUID?
    var startedAt: Date = Date.now
    var endedAt: Date?
    var isRest: Bool = false
    var notes: String = ""
    /// Bodyweight that day, for bodyweight and assisted lifts.
    var bodyweight: Double?
    @Relationship(deleteRule: .cascade, inverse: \WorkoutEntry.workout) var entries: [WorkoutEntry] = []

    init(name: String, templateID: UUID? = nil) {
        self.name = name
        self.templateID = templateID
    }

    var sortedEntries: [WorkoutEntry] { entries.sorted { $0.order < $1.order } }
}

/// One exercise inside a workout. Copies the name and kind, so history survives later edits.
@Model
final class WorkoutEntry {
    var uuid: UUID = UUID()
    var order: Int = 0
    var exerciseKey: String = ""
    var exerciseName: String = ""
    var kindRaw: String = ExerciseKind.weighted.rawValue
    var notes: String = ""
    /// Straight sets on the card when the workout ended, done or not.
    var plannedSets: Int = 0
    /// Copy of the workout's end, so history can be fetched per exercise.
    var finishedAt: Date?

    // The target as it stood when the exercise was added.
    var targetAction: String = ""
    var targetWeight: Double?
    var targetAmounts: [Int] = []
    var targetReason: String = ""
    var plateauSessions: Int = 0
    var deloadWeight: Double?
    var plateauLow: Int?
    var plateauHigh: Int?

    var workout: Workout?
    @Relationship(deleteRule: .cascade, inverse: \SetEntry.entry) var sets: [SetEntry] = []

    init(restoring r: Backup.EntryRecord) {
        uuid = r.uuid; order = r.order
        exerciseKey = r.exerciseKey; exerciseName = r.exerciseName; kindRaw = r.kindRaw
        notes = r.notes; plannedSets = r.plannedSets; finishedAt = r.finishedAt
        targetAction = r.targetAction; targetReason = r.targetReason
        targetWeight = r.targetWeight; targetAmounts = r.targetAmounts
        plateauSessions = r.plateauSessions; deloadWeight = r.deloadWeight
        plateauLow = r.plateauLow; plateauHigh = r.plateauHigh
    }

    init(exercise: Exercise, order: Int) {
        exerciseKey = exercise.key
        exerciseName = exercise.name
        kindRaw = exercise.kindRaw
        self.order = order
    }

    var kind: ExerciseKind { ExerciseKind(rawValue: kindRaw) ?? .weighted }
    var sortedSets: [SetEntry] { sets.sorted { $0.order < $1.order } }
    /// Everything except warm-ups. This is what counts as volume.
    var workingSets: [SetEntry] { sortedSets.filter(\.type.countsTowardVolume) }
    /// Straight sets only, without warm-ups and drop sets. This is what targets are built from.
    var targetSets: [SetEntry] { sortedSets.filter(\.type.countsTowardTarget) }
    var nextSet: SetEntry? { sortedSets.first { !$0.isDone } }
    /// Zero is a real answer for bodyweight work, but not for a bar, or a first go on an assisted machine.
    func needsWeight(_ weight: Double) -> Bool {
        weight == 0 && (!kind.allowsZeroWeight || (kind == .assisted && targetWeight == nil))
    }
    /// What still has to be entered before a set can be logged, e.g. "weight and reps". Nil when it's ready.
    func missing(weight: Double, amount: Int) -> String? {
        let parts = [needsWeight(weight) ? (kind == .assisted ? "assistance" : "weight") : nil,
                     amount < 1 ? kind.amountLabel.lowercased() : nil].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " and ")
    }
    func missing(in set: SetEntry) -> String? { missing(weight: set.weight, amount: set.amount) }
    var isComplete: Bool { !sets.isEmpty && sets.allSatisfy(\.isDone) }
    /// The working sets done so far, e.g. "185 × 6, 185 × 5, drop 145 × 8".
    var loggedText: String {
        workingSets.filter(\.isDone).map {
            ($0.type == .drop ? "drop " : "") + Format.set(weight: $0.weight, amount: $0.amount, kind: kind)
        }.joined(separator: ", ")
    }
}

@Model
final class SetEntry {
    var uuid: UUID = UUID()
    var order: Int = 0
    /// Nil in databases from before set types existed; `isWarmup` then decides.
    var typeRaw: String?
    private(set) var isWarmup: Bool = false
    var weight: Double = 0
    /// Reps, or seconds for timed exercises.
    var amount: Int = 0
    /// Reps left in the tank. Nil when not logged.
    var repsLeft: Int?
    var isDone: Bool = false
    var completedAt: Date?
    var entry: WorkoutEntry?

    init(order: Int, weight: Double, amount: Int, type: SetType = .normal) {
        self.order = order
        self.weight = weight
        self.amount = amount
        typeRaw = type.rawValue
        isWarmup = type == .warmup
    }

    var type: SetType {
        get { typeRaw.flatMap(SetType.init) ?? (isWarmup ? .warmup : .normal) }
        set {
            typeRaw = newValue.rawValue
            isWarmup = newValue == .warmup
        }
    }
}
