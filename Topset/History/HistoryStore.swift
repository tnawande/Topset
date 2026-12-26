import Foundation
import SwiftData

/// Reads and changes finished workouts.
///
/// Targets are worked out from history when a workout starts and records when they are shown, so both follow
/// a change by themselves. The exception is a workout already in progress, which `refreshTargets` updates.
@MainActor
struct HistoryStore {
    let context: ModelContext
    private var flow: WorkoutFlow { WorkoutFlow(context: context) }

    struct Week: Identifiable {
        let start: Date
        let workouts: [Workout]
        var id: Date { start }
        var workingSets: Int { workouts.reduce(0) { $0 + $1.doneWorkingSets } }
    }

    /// Groups workouts by the week they started in. Keeps their order.
    static func weeks(_ workouts: [Workout], calendar: Calendar = .current) -> [Week] {
        var order: [Date] = [], groups: [Date: [Workout]] = [:]
        for workout in workouts {
            let start = Days.weekStart(of: workout.startedAt, calendar: calendar)
            if groups[start] == nil { order.append(start) }
            groups[start, default: []].append(workout)
        }
        return order.map { Week(start: $0, workouts: groups[$0] ?? []) }
    }

    // MARK: Changes

    func edit(_ set: SetEntry, weight: Double, amount: Int, repsLeft: Int?, type: SetType) {
        set.weight = max(0, weight)
        set.amount = max(0, amount)
        set.repsLeft = repsLeft
        if set.type != type { set.type = type }
        context.commit()
        refreshTargets([set.entry?.exerciseKey].compactMap(\.self))
    }

    /// True when nothing would be left of the workout without this set.
    func isLastSet(_ set: SetEntry) -> Bool { (set.entry?.workout?.entries.reduce(0) { $0 + $1.sets.count } ?? 0) <= 1 }

    /// Removes a set, as if it had never been planned. An exercise with no sets left goes too, and so does an empty workout.
    func delete(_ set: SetEntry) {
        guard let entry = set.entry, let workout = entry.workout else { return }
        if isLastSet(set) { return delete(workout) }
        let key = entry.exerciseKey
        if set.type.countsTowardTarget { entry.plannedSets = max(0, entry.plannedSets - 1) }
        if entry.sets.count == 1 { flow.remove(entry) } else { flow.remove(set) }
        refreshTargets([key])
    }

    func delete(_ workout: Workout) {
        let keys = workout.entries.map(\.exerciseKey), day = flow.template(of: workout), id = workout.uuid
        context.delete(workout)
        if let day {
            // "Up next" follows the day you did last, so it mustn't point at a deleted workout.
            let dayID: UUID? = day.uuid
            var latest = FetchDescriptor<Workout>(predicate: #Predicate { $0.templateID == dayID && $0.endedAt != nil && $0.uuid != id },
                                                  sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
            latest.fetchLimit = 1
            day.lastUsed = (try? context.fetch(latest))?.first?.startedAt
        }
        context.commit()
        refreshTargets(keys)
    }

    /// Exercises you haven't started yet in the current workout get a new target if theirs has changed.
    private func refreshTargets(_ keys: [String]) {
        for entry in flow.active()?.entries ?? [] where keys.contains(entry.exerciseKey) && !entry.sets.contains(where: \.isDone) {
            guard let exercise = context.exercise(entry.exerciseKey) else { continue }
            let new = flow.target(for: exercise, sets: max(1, entry.targetSets.count), bodyweight: entry.workout?.bodyweight)
            if new.weight != entry.targetWeight || new.amounts != entry.targetAmounts || new.reason != entry.targetReason { flow.replan(entry) }
        }
    }

    // MARK: Records

    /// Every record ever set in this exercise, by set.
    func records(_ key: String, kind: ExerciseKind) -> [UUID: [Records.Kind]] {
        let entries = (try? context.fetch(FetchDescriptor<WorkoutEntry>(
            predicate: #Predicate { $0.exerciseKey == key && $0.finishedAt != nil }, sortBy: [SortDescriptor(\.finishedAt)]))) ?? []
        return Records.find(in: entries.filter { $0.kind == kind }.map { entry in
            .init(sets: entry.targetSets.filter(\.isDone).map { .init(id: $0.uuid, weight: $0.weight, amount: $0.amount) },
                  bodyweight: entry.workout?.bodyweight)
        }, kind: kind)
    }

    /// Records set in one workout.
    func records(in workout: Workout) -> [UUID: [Records.Kind]] {
        let ids = Set(workout.entries.flatMap(\.sets).map(\.uuid))
        var found: [UUID: [Records.Kind]] = [:]
        for entry in workout.entries {
            for (id, kinds) in records(entry.exerciseKey, kind: entry.kind) where ids.contains(id) { found[id] = kinds }
        }
        return found
    }
}

extension Workout {
    var doneWorkingSets: Int { entries.reduce(0) { $0 + $1.workingSets.filter(\.isDone).count } }
    var duration: TimeInterval { (endedAt ?? .now).timeIntervalSince(startedAt) }
}
