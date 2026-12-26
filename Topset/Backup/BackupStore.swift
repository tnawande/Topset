import Foundation
import SwiftData

/// Moves data between the database and a `Backup`.
@MainActor
struct BackupStore {
    let context: ModelContext
    /// Where the copy made just before a restore is kept, so the restore can be undone.
    var undoFile = URL.applicationSupportDirectory.appending(path: "before-restore.json")

    // MARK: Export

    /// Sorted, so the same data always gives the same file.
    func snapshot(bodyweight: Double, at date: Date = .now) throws -> Backup {
        Backup(
            exportedAt: date, bodyweightSetting: bodyweight,
            exercises: try context.fetch(FetchDescriptor<Exercise>()).map(record).sorted { $0.key < $1.key },
            templates: try context.fetch(FetchDescriptor<WorkoutTemplate>()).map(record)
                .sorted { ($0.order, $0.uuid.uuidString) < ($1.order, $1.uuid.uuidString) },
            workouts: try context.fetch(FetchDescriptor<Workout>()).map(record)
                .sorted { ($0.startedAt, $0.uuid.uuidString) < ($1.startedAt, $1.uuid.uuidString) })
    }

    private func record(_ e: Exercise) -> Backup.ExerciseRecord {
        .init(key: e.key, name: e.name, equipment: e.equipment, category: e.category, kindRaw: e.kindRaw, notes: e.notes,
              instructions: e.instructions, imageNames: e.imageNames, primaryRaw: e.primaryRaw, secondaryRaw: e.secondaryRaw,
              low: e.low, high: e.high, restSeconds: e.restSeconds, increment: e.increment,
              isFavourite: e.isFavourite, isCustom: e.isCustom, isHidden: e.isHidden,
              startingWeight: e.startingWeight, plateLoaded: e.plateLoaded)
    }

    private func record(_ t: WorkoutTemplate) -> Backup.TemplateRecord {
        .init(uuid: t.uuid, name: t.name, order: t.order, isRest: t.isRest, lastUsed: t.lastUsed,
              items: t.sortedItems.map { .init(exerciseKey: $0.exerciseKey, sets: $0.sets, order: $0.order) })
    }

    private func record(_ w: Workout) -> Backup.WorkoutRecord {
        .init(uuid: w.uuid, name: w.name, templateID: w.templateID, startedAt: w.startedAt, endedAt: w.endedAt,
              isRest: w.isRest, notes: w.notes, bodyweight: w.bodyweight, entries: w.sortedEntries.map(record))
    }

    private func record(_ e: WorkoutEntry) -> Backup.EntryRecord {
        .init(uuid: e.uuid, order: e.order, exerciseKey: e.exerciseKey, exerciseName: e.exerciseName, kindRaw: e.kindRaw,
              notes: e.notes, plannedSets: e.plannedSets, finishedAt: e.finishedAt, targetAction: e.targetAction,
              targetReason: e.targetReason, targetWeight: e.targetWeight, targetAmounts: e.targetAmounts,
              plateauSessions: e.plateauSessions, deloadWeight: e.deloadWeight, plateauLow: e.plateauLow,
              plateauHigh: e.plateauHigh, sets: e.sortedSets.map(record))
    }

    private func record(_ s: SetEntry) -> Backup.SetRecord {
        .init(uuid: s.uuid, order: s.order, typeRaw: s.type.rawValue, weight: s.weight, amount: s.amount,
              repsLeft: s.repsLeft, isDone: s.isDone, completedAt: s.completedAt)
    }

    // MARK: Restore

    /// Replaces everything with the backup, in one save: it all happens or none of it does.
    /// What was there before goes to `undoFile` first.
    func restore(_ backup: Backup, currentBodyweight: Double) throws {
        guard WorkoutFlow(context: context).active() == nil else { throw BackupError.workoutInProgress }
        let before = try snapshot(bodyweight: currentBodyweight).encoded()
        try FileManager.default.createDirectory(at: undoFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try before.write(to: undoFile, options: .atomic)
        try replaceAll(with: backup)
    }

    var undoBackup: Backup? { (try? Data(contentsOf: undoFile)).flatMap { try? Backup.decode($0) } }

    /// Puts back what the last restore replaced.
    func undoRestore() throws -> Backup {
        guard WorkoutFlow(context: context).active() == nil else { throw BackupError.workoutInProgress }
        let backup = try Backup.decode(Data(contentsOf: undoFile))
        try replaceAll(with: backup)
        try? FileManager.default.removeItem(at: undoFile)
        return backup
    }

    private func replaceAll(with backup: Backup) throws {
        do {
            for workout in try context.fetch(FetchDescriptor<Workout>()) { context.delete(workout) }
            for template in try context.fetch(FetchDescriptor<WorkoutTemplate>()) { context.delete(template) }

            // Exercises are updated in place, because their key is unique. Built-in ones that a
            // backup from an older app version doesn't know about are kept.
            var existing: [String: Exercise] = [:]
            for exercise in try context.fetch(FetchDescriptor<Exercise>()) { existing[exercise.key] = exercise }
            let wanted = Set(backup.exercises.map(\.key))
            for exercise in existing.values where exercise.isCustom && !wanted.contains(exercise.key) { context.delete(exercise) }
            for record in backup.exercises {
                let exercise = existing[record.key] ?? Exercise(key: record.key, name: record.name)
                if existing[record.key] == nil { context.insert(exercise) }
                apply(record, to: exercise)
            }
            backup.templates.forEach(insert)
            backup.workouts.forEach(insert)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func apply(_ r: Backup.ExerciseRecord, to e: Exercise) {
        e.name = r.name; e.equipment = r.equipment; e.category = r.category; e.kindRaw = r.kindRaw; e.notes = r.notes
        e.instructions = r.instructions; e.imageNames = r.imageNames
        e.primaryRaw = r.primaryRaw; e.secondaryRaw = r.secondaryRaw
        e.low = r.low; e.high = r.high; e.restSeconds = r.restSeconds; e.increment = r.increment
        e.isFavourite = r.isFavourite; e.isCustom = r.isCustom; e.isHidden = r.isHidden
        e.startingWeight = r.startingWeight; e.plateLoaded = r.plateLoaded
    }

    private func insert(_ r: Backup.TemplateRecord) {
        let template = WorkoutTemplate(name: r.name, order: r.order, isRest: r.isRest)
        template.uuid = r.uuid
        template.lastUsed = r.lastUsed
        context.insert(template)
        template.items = r.items.map { TemplateItem(exerciseKey: $0.exerciseKey, sets: $0.sets, order: $0.order) }
    }

    private func insert(_ r: Backup.WorkoutRecord) {
        let workout = Workout(name: r.name, templateID: r.templateID)
        workout.uuid = r.uuid
        workout.startedAt = r.startedAt; workout.endedAt = r.endedAt
        workout.isRest = r.isRest; workout.notes = r.notes; workout.bodyweight = r.bodyweight
        context.insert(workout)
        for record in r.entries {
            let entry = WorkoutEntry(restoring: record)
            context.insert(entry)
            entry.workout = workout
            for item in record.sets {
                let set = SetEntry(order: item.order, weight: item.weight, amount: item.amount,
                                   type: SetType(rawValue: item.typeRaw) ?? .normal)
                set.uuid = item.uuid; set.repsLeft = item.repsLeft
                set.isDone = item.isDone; set.completedAt = item.completedAt
                context.insert(set)
                set.entry = entry
            }
        }
    }
}
