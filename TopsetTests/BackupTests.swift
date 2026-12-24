import Foundation
import SwiftData
import Testing
@testable import Topset

@MainActor struct BackupTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    /// A context crashes once its container is gone, so containers stay alive until the test ends.
    private final class Kept { var containers: [ModelContainer] = [] }
    private let kept = Kept()

    private func store(_ container: ModelContainer) -> BackupStore {
        kept.containers.append(container)
        return BackupStore(context: container.mainContext, undoFile: folder.appending(path: "undo.json"))
    }

    /// Made-up data covering every field, with its workout in progress finished so restoring is allowed.
    private func filled(finished: Bool = true) throws -> ModelContainer {
        let container = try Persistence.container(inMemory: true)
        FixtureRecorder.fill(container.mainContext)
        if finished {
            let flow = WorkoutFlow(context: container.mainContext)
            flow.finish(try #require(flow.active()), updateTemplate: false)
        }
        try container.mainContext.save()
        return container
    }

    /// Export, write a real file, restore into an empty database on disk, reopen it, export again: identical bytes.
    @Test func fullRoundTripThroughFilesAndDisk() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let date = Date.now
        let original = try store(filled(finished: false)).snapshot(bodyweight: 181.6, at: date).encoded()
        let file = folder.appending(path: "backup.json"), database = folder.appending(path: "new.store")
        try original.write(to: file)

        do {
            let fresh = try Persistence.open(at: database)
            try store(fresh).restore(Backup.decode(Data(contentsOf: file)), currentBodyweight: 0)
        }
        let reopened = try Persistence.open(at: database)
        #expect(try store(reopened).snapshot(bodyweight: 181.6, at: date).encoded() == original)

        // The workout in progress comes back in progress, with its links intact.
        let running = try #require(WorkoutFlow(context: reopened.mainContext).active())
        #expect(running.sortedEntries.map { $0.sets.count } == [4, 4])
        #expect(running.sortedEntries[0].sortedSets.map(\.type) == [.warmup, .normal, .failure, .drop])
        #expect(WorkoutFlow(context: reopened.mainContext).template(of: running)?.name == "Push")
    }

    /// The real catalogue and starter days, and a restore over data that is already there.
    @Test func restoreReplacesExistingData() throws {
        let source = try Persistence.container(inMemory: true)
        try Catalogue.seed(source.mainContext)
        try StarterTemplates.seed(source.mainContext)
        let flow = WorkoutFlow(context: source.mainContext)
        let template = try #require(try source.mainContext.fetch(FetchDescriptor<WorkoutTemplate>()).first { $0.name == "Legs" })
        let workout = flow.start(template, bodyweight: 180)
        workout.entries.flatMap(\.sets).forEach { flow.edit($0, weight: 100, amount: 8, repsLeft: nil); flow.log($0) }
        flow.finish(workout, updateTemplate: false)
        let backup = try store(source).snapshot(bodyweight: 180)

        let target = try filled()
        try Catalogue.seed(target.mainContext)
        try store(target).restore(backup, currentBodyweight: 170)
        #expect(try store(target).snapshot(bodyweight: 180, at: backup.exportedAt) == backup)
        #expect(target.mainContext.exercise("custom-0001") == nil)
        // Restored history feeds the next target.
        #expect(WorkoutFlow(context: target.mainContext).history("Barbell_Squat").count == 1)
    }

    @Test func restoreCanBeUndone() throws {
        let container = try filled()
        let store = store(container), date = Date.now
        let before = try store.snapshot(bodyweight: 175, at: date)
        let empty = Backup(exportedAt: date, bodyweightSetting: 0, exercises: [], templates: [], workouts: [])
        try store.restore(empty, currentBodyweight: 175)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<SetEntry>()) == 0)
        let undone = try store.undoRestore()
        #expect(undone.bodyweightSetting == 175)
        #expect(try store.snapshot(bodyweight: 175, at: date) == before)
        #expect(store.undoBackup == nil)
    }

    @Test func aWorkoutInProgressIsNeverReplaced() throws {
        let store = try store(filled(finished: false))
        let backup = try store.snapshot(bodyweight: 0)
        #expect(throws: BackupError.workoutInProgress) { try store.restore(backup, currentBodyweight: 0) }
    }

    @Test func badFilesAreRejectedBeforeAnythingChanges() throws {
        let good = try store(filled()).snapshot(bodyweight: 0)
        #expect(throws: BackupError.notABackup) { try Backup.decode(Data("{}".utf8)) }
        #expect(throws: BackupError.notABackup) { try Backup.decode(Data("not json".utf8)) }

        var newer = good; newer.version = Backup.currentVersion + 1
        #expect(throws: BackupError.tooNew) { try Backup.decode(newer.encoded()) }

        func isDamaged(_ change: (inout Backup) -> Void) throws -> Bool {
            var copy = good
            change(&copy)
            do { _ = try Backup.decode(copy.encoded()); return false } catch BackupError.damaged { return true }
        }
        #expect(try isDamaged { $0.workouts.append($0.workouts[0]) })
        #expect(try isDamaged { $0.exercises.removeAll() })
        #expect(try isDamaged { $0.workouts[0].entries[0].sets[0].typeRaw = "mystery" })
        #expect(try isDamaged { $0.workouts[0].entries[0].kindRaw = "mystery" })
        #expect(try !isDamaged { _ in })
        let cut = try good.encoded().dropLast(200)
        #expect(throws: (any Error).self) { try Backup.decode(Data(cut)) }
    }

    /// Files exported by earlier versions must keep opening. They are recorded next to the databases.
    @Test(arguments: 2...MigrationTests.latest) func olderBackupsStillRestore(_ version: Int) throws {
        let data = try Data(contentsOf: MigrationTests.fixture(version, "json"))
        let backup = try Backup.decode(data)
        #expect(backup.workouts.count == 2 && backup.setCount == 12) // 16 sets, 4 of them not logged yet.
        let target = store(try Persistence.container(inMemory: true))
        try target.restore(backup, currentBodyweight: 0)
        #expect(try target.snapshot(bodyweight: backup.bodyweightSetting, at: backup.exportedAt) == backup)
    }

    /// Fails when a stored property is added to a model but forgotten in the backup.
    @Test func everyStoredPropertyIsExported() throws {
        let data = try store(filled()).snapshot(bodyweight: 1).encoded()
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        func keys(_ objects: [[String: Any]]) -> Set<String> { Set(objects.flatMap(\.keys)) }
        let exercises = try #require(json["exercises"] as? [[String: Any]])
        let templates = try #require(json["templates"] as? [[String: Any]])
        let workouts = try #require(json["workouts"] as? [[String: Any]])
        let entries = workouts.flatMap { $0["entries"] as? [[String: Any]] ?? [] }
        let exported = [
            "Exercise": keys(exercises), "WorkoutTemplate": keys(templates), "Workout": keys(workouts), "WorkoutEntry": keys(entries),
            "TemplateItem": keys(templates.flatMap { $0["items"] as? [[String: Any]] ?? [] }),
            "SetEntry": keys(entries.flatMap { $0["sets"] as? [[String: Any]] ?? [] }),
        ]
        for entity in Persistence.schema.entities {
            var stored = Set(entity.attributes.map(\.name))
            stored.remove("isWarmup") // Older form of typeRaw, which is exported.
            let missing = stored.subtracting(exported[entity.name] ?? [])
            #expect(missing.isEmpty, "\(entity.name) properties missing from Backup: \(missing.sorted())")
        }
    }
}
