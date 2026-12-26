import Foundation
import SwiftData
import Testing
@testable import Topset

/// Writes `schema-N.store`, a database with made-up data in the current schema, `schema-N.txt`, a list of its
/// stored properties, and `schema-N.json`, the same data as a backup file. It only runs when asked:
///
///     TEST_RUNNER_FIXTURE_OUT=/tmp/schema-3 xcodebuild test … -only-testing:TopsetTests/FixtureRecorder
///     sqlite3 /tmp/schema-3.store "PRAGMA wal_checkpoint(TRUNCATE); PRAGMA journal_mode=DELETE; VACUUM;"
///
/// Then copy the three files into `TopsetTests/Fixtures`.
@MainActor struct FixtureRecorder {
    nonisolated static var output: String? { ProcessInfo.processInfo.environment["FIXTURE_OUT"] }

    @Test(.enabled(if: output != nil)) func record() throws {
        let base = try #require(Self.output)
        let container = try Persistence.container(url: URL(filePath: base + ".store"))
        Self.fill(container.mainContext)
        try container.mainContext.save()
        try BackupStore(context: container.mainContext)
            .snapshot(bodyweight: 178.4, at: Date(timeIntervalSinceReferenceDate: 800_000_000.125))
            .encoded().write(to: URL(filePath: base + ".json"))
        try Persistence.schemaDescription.write(toFile: base + ".txt", atomically: true, encoding: .utf8)
    }

    static func fill(_ context: ModelContext) {
        let day = Date(timeIntervalSinceReferenceDate: 800_000_000.125)
        let bench = Exercise(key: "Barbell_Bench_Press_-_Medium_Grip", name: "Barbell Bench Press - Medium Grip")
        bench.equipment = "barbell"
        bench.primary = [.chest]
        bench.secondary = [.triceps, .frontDelts]
        bench.instructions = ["Lie back.", "Press."]
        bench.imageNames = ["bench_0.heic"]
        bench.low = 5; bench.high = 8; bench.increment = 2.5; bench.restSeconds = 210
        bench.isFavourite = true
        bench.startingWeight = 33.5
        let machine = Exercise(key: "custom-0001", name: "Iso Row ✊")
        machine.equipment = "machine"; machine.isCustom = true; machine.kind = .assisted
        machine.notes = "Seat 4, thumbless grip"
        machine.plateLoaded = true
        machine.primary = [.lats]
        let hidden = Exercise(key: "custom-0002", name: "Deleted machine")
        hidden.isCustom = true; hidden.isHidden = true; hidden.category = "stretching"
        [bench, machine, hidden].forEach(context.insert)

        let template = WorkoutTemplate(name: "Push", order: 0)
        template.lastUsed = day
        context.insert(template)
        template.items = [TemplateItem(exerciseKey: bench.key, sets: 4, order: 0), TemplateItem(exerciseKey: machine.key, sets: 2, order: 1)]
        context.insert(WorkoutTemplate(name: "Rest", order: 1, isRest: true))

        for (index, isRunning) in [false, true].enumerated() {
            let workout = Workout(name: "Push", templateID: template.uuid)
            workout.startedAt = day.addingTimeInterval(Double(index) * 604_800)
            workout.endedAt = isRunning ? nil : workout.startedAt.addingTimeInterval(3_600)
            workout.bodyweight = 178.4
            workout.notes = "Slept badly"
            context.insert(workout)
            for (order, exercise) in [bench, machine].enumerated() {
                let entry = WorkoutEntry(exercise: exercise, order: order)
                context.insert(entry)
                entry.workout = workout
                entry.notes = "Felt strong"
                entry.plannedSets = 3
                entry.finishedAt = workout.endedAt
                entry.targetAction = "addReps"; entry.targetWeight = 135; entry.targetAmounts = [8, 7, 7]
                entry.targetReason = "Last time: 7, 7, 7 at 135 lb."
                entry.plateauSessions = 3; entry.deloadWeight = 122.5; entry.plateauLow = 8; entry.plateauHigh = 12
                for number in 0..<4 {
                    let set = SetEntry(order: number, weight: number == 0 ? 65 : 137.5, amount: 9 - number, type: [.warmup, .normal, .failure, .drop][number])
                    context.insert(set)
                    set.entry = entry
                    set.isDone = !(isRunning && number > 1)
                    set.completedAt = set.isDone ? workout.startedAt.addingTimeInterval(Double(number) * 180) : nil
                    set.repsLeft = number == 2 ? 1 : nil
                }
            }
        }
    }
}
