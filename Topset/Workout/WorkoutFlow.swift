import Foundation
import SwiftData

/// Every change to a live workout goes through here and is written to disk before returning.
@MainActor
struct WorkoutFlow {
    let context: ModelContext

    // MARK: Start

    func active() -> Workout? {
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt == nil },
                                                  sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Returns the workout already in progress if there is one: two can never run at once.
    @discardableResult
    func start(_ template: WorkoutTemplate?, bodyweight: Double?) -> Workout {
        if let running = active() { return running }
        let workout = Workout(name: template?.name ?? "Workout", templateID: template?.uuid)
        workout.bodyweight = bodyweight
        context.insert(workout)
        for item in template?.sortedItems ?? [] {
            guard let exercise = context.exercise(item.exerciseKey), !exercise.isHidden else { continue }
            append(exercise, sets: item.sets, to: workout)
        }
        context.commit()
        return workout
    }

    // MARK: Rest days

    var plan: Plan {
        Plan(days: (try? context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.order)]))) ?? [],
             done: (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil },
                                                                sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))) ?? [])
    }

    /// Only one a day, and never on a day you trained. Returns false if it wasn't logged.
    ///
    /// The plan moves on only if a rest day was up next. One taken early is saved without a day of the plan,
    /// like an empty workout, so whatever was up next stays up next.
    @discardableResult
    func logRestDay(_ chosen: WorkoutTemplate, now: Date = .now, calendar: Calendar = .current) -> Bool {
        let plan = plan
        guard plan.today(now: now, calendar: calendar) == .open else { return false }
        let planned = plan.upNext.flatMap { $0.isRest ? $0 : nil }
        let day = Workout(name: (planned ?? chosen).name, templateID: planned?.uuid)
        day.isRest = true
        (day.startedAt, day.endedAt) = (now, now)
        planned?.lastUsed = now
        context.insert(day)
        context.commit()
        return true
    }

    func undoRestDay(now: Date = .now, calendar: Calendar = .current) {
        erase(restDays(on: now, calendar))
        context.commit()
    }

    private func restDays(on date: Date, _ calendar: Calendar) -> [Workout] {
        plan.done.filter { $0.isRest && calendar.isDate($0.startedAt, inSameDayAs: date) }
    }

    /// Deletes finished workouts, without saving yet. "Up next" follows the day you did last, so it goes back too.
    func erase(_ workouts: [Workout]) {
        let gone = Set(workouts.map(\.uuid)), left = plan.done.filter { !gone.contains($0.uuid) }
        for workout in workouts {
            template(of: workout)?.lastUsed = left.first { $0.templateID == workout.templateID }?.startedAt
        }
        workouts.forEach(context.delete)
    }

    // MARK: Exercises

    @discardableResult
    func add(_ exercise: Exercise, to workout: Workout, sets: Int = 3) -> WorkoutEntry {
        let entry = append(exercise, sets: sets, to: workout)
        context.commit()
        return entry
    }

    @discardableResult
    private func append(_ exercise: Exercise, sets: Int, to workout: Workout) -> WorkoutEntry {
        let entry = WorkoutEntry(exercise: exercise, order: (workout.entries.map(\.order).max() ?? -1) + 1)
        context.insert(entry)
        entry.workout = workout
        plan(entry, for: exercise, sets: sets)
        return entry
    }

    /// Puts another exercise in the same place. Sets already logged stay, as their own entry.
    @discardableResult
    func swap(_ entry: WorkoutEntry, for exercise: Exercise) -> WorkoutEntry {
        guard let workout = entry.workout else { return entry }
        let doneCount = entry.targetSets.filter(\.isDone).count
        let remaining = max(1, entry.targetSets.count - doneCount)
        let replacement = append(exercise, sets: remaining, to: workout)
        var entries = workout.sortedEntries.filter { $0 !== replacement }
        let index = entries.firstIndex { $0 === entry } ?? entries.endIndex
        if entry.sets.contains(where: \.isDone) {
            // Remember the plan, so one good set out of three never earns a weight increase.
            entry.plannedSets = entry.targetSets.count
            for set in entry.sets where !set.isDone { delete(set) }
            entries.insert(replacement, at: min(index + 1, entries.endIndex))
        } else {
            entries.insert(replacement, at: index)
            entries.removeAll { $0 === entry }
            workout.entries.removeAll { $0 === entry }
            context.delete(entry)
        }
        renumber(entries)
        context.commit()
        return replacement
    }

    func remove(_ entry: WorkoutEntry) {
        let workout = entry.workout
        workout?.entries.removeAll { $0 === entry }
        context.delete(entry)
        renumber(workout?.sortedEntries ?? [])
        context.commit()
    }

    func move(_ workout: Workout, from: IndexSet, to: Int) {
        var entries = workout.sortedEntries
        let moving = from.map { entries[$0] }
        let destination = to - from.count { $0 < to }
        for index in from.reversed() { entries.remove(at: index) }
        entries.insert(contentsOf: moving, at: destination)
        renumber(entries)
        context.commit()
    }

    private func renumber(_ entries: [WorkoutEntry]) {
        for (index, entry) in entries.enumerated() where entry.order != index { entry.order = index }
    }

    // MARK: Targets

    /// Finished sessions of this exercise, newest first.
    func history(_ key: String, limit: Int = 20) -> [WorkoutEntry] {
        var descriptor = FetchDescriptor<WorkoutEntry>(
            predicate: #Predicate { $0.exerciseKey == key && $0.finishedAt != nil },
            sortBy: [SortDescriptor(\.finishedAt, order: .reverse)])
        descriptor.fetchLimit = limit
        return ((try? context.fetch(descriptor)) ?? []).filter { $0.workingSets.contains(where: \.isDone) }
    }

    func target(for exercise: Exercise, sets: Int, bodyweight: Double?) -> OverloadEngine.Target {
        // If you change how an exercise is logged, old numbers mean something else.
        let sessions = history(exercise.key).filter { $0.kindRaw == exercise.kindRaw }.map(\.session)
        return OverloadEngine.nextTarget(
            history: sessions,
            settings: .init(kind: exercise.kind, low: exercise.low, high: exercise.high, increment: exercise.increment),
            setCount: sets, bodyweight: bodyweight)
    }

    private func plan(_ entry: WorkoutEntry, for exercise: Exercise, sets: Int) {
        let target = target(for: exercise, sets: sets, bodyweight: entry.workout?.bodyweight)
        entry.kindRaw = exercise.kindRaw
        entry.targetAction = target.action.rawValue
        entry.targetWeight = target.weight
        entry.targetAmounts = target.amounts
        entry.targetReason = target.reason
        entry.plateauSessions = target.plateau?.flatSessions ?? 0
        entry.deloadWeight = target.plateau?.deloadWeight
        entry.plateauLow = target.plateau?.newLow
        entry.plateauHigh = target.plateau?.newHigh
        for (index, amount) in target.amounts.enumerated() {
            let set = SetEntry(order: index, weight: target.weight ?? 0, amount: amount)
            context.insert(set)
            set.entry = entry
        }
    }

    /// Recalculates an exercise after its settings change. Logged sets and warm-ups are kept.
    func replan(_ entry: WorkoutEntry) {
        guard let exercise = context.exercise(entry.exerciseKey) else { return }
        guard !entry.sets.contains(where: \.isDone) else { return }
        let warmups = entry.sortedSets.filter { $0.type == .warmup }
        let drops = entry.sortedSets.filter { $0.type == .drop }
        let count = max(1, entry.targetSets.count)
        for set in entry.targetSets { delete(set) }
        plan(entry, for: exercise, sets: count)
        renumber(sets: warmups + entry.targetSets + drops)
        context.commit()
    }

    /// Takes the suggested lighter weight for today's remaining sets.
    func deload(_ entry: WorkoutEntry) {
        guard let weight = entry.deloadWeight else { return }
        let stuck = entry.targetWeight ?? weight
        for set in entry.targetSets where !set.isDone { set.weight = weight }
        entry.targetWeight = weight
        entry.targetReason = "Deload: about 10% lighter to recover, then build back up past "
            + "\(Format.weight(stuck, kind: entry.kind))."
        entry.plateauSessions = 0
        context.commit()
    }

    /// Switches the exercise to the suggested rep range and recalculates.
    func takeNewRange(_ entry: WorkoutEntry) {
        guard let low = entry.plateauLow, let high = entry.plateauHigh,
              let exercise = context.exercise(entry.exerciseKey) else { return }
        exercise.low = low
        exercise.high = high
        entry.plateauSessions = 0
        replan(entry)
        entry.plateauSessions = 0
        let isLighter = entry.targetAction == OverloadEngine.Action.reduce.rawValue
        entry.targetReason = "New range: \(low)–\(high) reps. " + (isLighter
            ? "\(Format.weight(entry.targetWeight ?? 0, kind: entry.kind)) should put you near \(low) reps, then build up."
            : entry.targetReason)
        context.commit()
    }

    // MARK: Sets

    func log(_ set: SetEntry) {
        set.isDone = true
        set.completedAt = .now
        fillEmptySets(after: set)
        context.commit()
    }

    /// The first time through an exercise, sets that are still blank start from what you just did.
    private func fillEmptySets(after set: SetEntry) {
        guard set.type.countsTowardTarget, let entry = set.entry else { return }
        for later in entry.targetSets where later.order > set.order && !later.isDone {
            if later.amount == 0 { later.amount = set.amount }
            if entry.needsWeight(later.weight) { later.weight = set.weight }
        }
    }

    func unlog(_ set: SetEntry) {
        set.isDone = false
        set.completedAt = nil
        context.commit()
    }

    /// Changes a set. A new weight carries over to later sets that were still on the old one.
    func edit(_ set: SetEntry, weight: Double, amount: Int, repsLeft: Int?) {
        let old = set.weight
        set.weight = max(0, weight)
        set.amount = max(0, amount)
        set.repsLeft = repsLeft
        if set.weight != old, set.type.countsTowardTarget {
            for later in set.entry?.targetSets ?? [] where later.order > set.order && !later.isDone && later.weight == old {
                later.weight = set.weight
            }
        }
        context.commit()
    }

    func setRepsLeft(_ set: SetEntry, _ value: Int?) {
        set.repsLeft = value
        context.commit()
    }

    func setType(_ set: SetEntry, _ type: SetType) {
        set.type = type
        context.commit()
    }

    func addSet(to entry: WorkoutEntry, type: SetType = .normal) {
        var sets = entry.sortedSets
        let straight = entry.targetSets
        let step = context.exercise(entry.exerciseKey)?.increment ?? 5
        /// A share of a weight, on the exercise's own increment.
        func share(_ part: Double, of weight: Double) -> Double {
            step > 0 ? (weight * part / step).rounded() * step : weight
        }
        let set: SetEntry
        switch type {
        case .warmup:
            // Half the working weight. Less help on an assisted machine would be harder, so that stays the same.
            let base = straight.first?.weight ?? 0
            let amount = straight.first?.amount == 0 ? 0 : entry.kind == .timed ? 15 : 8
            set = SetEntry(order: 0, weight: entry.kind == .assisted ? base : share(0.5, of: base), amount: amount, type: .warmup)
            sets.insert(set, at: sets.lastIndex { $0.type == .warmup }.map { $0 + 1 } ?? 0)
        case .drop:
            // About 20% off the set before it. On an assisted machine that means 20% more help.
            let before = entry.workingSets.last
            set = SetEntry(order: 0, weight: share(entry.kind == .assisted ? 1.2 : 0.8, of: before?.weight ?? 0),
                           amount: before?.amount ?? 0, type: .drop)
            sets.append(set)
        case .normal, .failure:
            set = SetEntry(order: 0, weight: straight.last?.weight ?? 0, amount: straight.last?.amount ?? entry.targetAmounts.first ?? 0, type: type)
            // Before any drop sets, which finish the exercise.
            sets.insert(set, at: straight.last.flatMap { last in sets.firstIndex { $0 === last } }.map { $0 + 1 } ?? sets.endIndex)
        }
        context.insert(set)
        set.entry = entry
        renumber(sets: sets)
        context.commit()
    }

    func remove(_ set: SetEntry) {
        guard let entry = set.entry else { return }
        delete(set)
        renumber(sets: entry.sortedSets)
        context.commit()
    }

    private func delete(_ set: SetEntry) {
        set.entry?.sets.removeAll { $0 === set }
        context.delete(set)
    }

    private func renumber(sets: [SetEntry]) {
        for (index, set) in sets.enumerated() where set.order != index { set.order = index }
    }

    // MARK: Finish

    func template(of workout: Workout) -> WorkoutTemplate? {
        guard let id = workout.templateID else { return nil }
        return try? context.fetch(FetchDescriptor<WorkoutTemplate>(predicate: #Predicate { $0.uuid == id })).first
    }

    /// True when exercises, their order or their number of working sets differ from the template.
    func differsFromTemplate(_ workout: Workout) -> Bool {
        guard let template = template(of: workout) else { return false }
        return layout(workout).map { "\($0.key)|\($0.sets)" } != template.sortedItems.map { "\($0.exerciseKey)|\($0.sets)" }
    }

    private func layout(_ workout: Workout) -> [(key: String, sets: Int)] {
        workout.sortedEntries.map { ($0.exerciseKey, max(1, $0.targetSets.count)) }
    }

    private func saveLayout(of workout: Workout, to template: WorkoutTemplate) {
        let old = template.items
        template.items = []
        old.forEach(context.delete)
        for (index, row) in layout(workout).enumerated() {
            let item = TemplateItem(exerciseKey: row.key, sets: row.sets, order: index)
            context.insert(item)
            item.template = template
        }
    }

    /// Ends the workout. Sets that were never logged are dropped, and it replaces a rest day logged the same day.
    func finish(_ workout: Workout, updateTemplate: Bool, calendar: Calendar = .current) {
        let template = template(of: workout)
        if updateTemplate, let template { saveLayout(of: workout, to: template) }
        let end = Date.now
        for entry in workout.entries {
            entry.plannedSets = max(entry.plannedSets, entry.targetSets.count)
            for set in entry.sets where !set.isDone { delete(set) }
        }
        for entry in workout.entries where entry.sets.isEmpty {
            workout.entries.removeAll { $0 === entry }
            context.delete(entry)
        }
        renumber(workout.sortedEntries)
        for entry in workout.entries { entry.finishedAt = end }
        erase(restDays(on: workout.startedAt, calendar))
        workout.endedAt = end
        // The day it started, so a workout past midnight has one date everywhere.
        template?.lastUsed = workout.startedAt
        context.commit()
    }

    func discard(_ workout: Workout) {
        context.delete(workout)
        context.commit()
    }
}

extension WorkoutEntry {
    /// What the overload engine needs to know: finished straight sets. A set marked "to failure" had nothing left.
    var session: OverloadEngine.Session {
        .init(sets: targetSets.filter(\.isDone).map {
                  .init(weight: $0.weight, amount: $0.amount, repsLeft: $0.type == .failure ? 0 : $0.repsLeft)
              },
              plannedSets: plannedSets, bodyweight: workout?.bodyweight)
    }
}
