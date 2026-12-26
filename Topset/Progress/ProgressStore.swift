import Foundation
import SwiftData
import SwiftUI

/// Reads finished workouts and turns them into the numbers on the Progress tab.
/// Nothing is stored, so an edited or deleted set changes everything here by itself.
@MainActor
struct ProgressStore {
    let context: ModelContext

    /// One exercise you've trained.
    struct Lift: Identifiable, Equatable {
        var key: String
        var name: String
        var summary: Strength.Summary
        var standing: [Strength.Standing]
        /// Sets that beat everything before them, by set.
        var records: [UUID: [Records.Kind]]
        /// The same records by session, for the list of sessions.
        var sessionRecords: [UUID: [Records.Kind]]
        var plateau: OverloadEngine.Plateau?
        var id: String { key }
        var kind: ExerciseKind { summary.kind }
        var latest: Strength.Point? { summary.points.last }
    }

    struct NewRecord: Identifiable, Equatable {
        var id: UUID
        var key: String
        var name: String
        var text: String
        var date: Date
    }

    struct Week: Identifiable, Equatable {
        var start: Date
        var sets = 0
        var rows: [WeeklySets.Row] = []
        /// Exercises without a muscle, which can't be counted below.
        var unassigned: [String] = []
        var id: Date { start }
    }

    struct Snapshot: Equatable {
        /// The one you did most recently first.
        var lifts: [Lift] = []
        /// Newest first.
        var records: [NewRecord] = []
        /// Every week from the first workout until now, oldest first, including weeks off.
        var weeks: [Week] = []
        var isEmpty: Bool { lifts.isEmpty }
    }

    func snapshot(now: Date = .now, calendar: Calendar = .current) -> Snapshot {
        let workouts = finished()
        var entries: [String: [WorkoutEntry]] = [:], order: [String] = []
        for workout in workouts.reversed() {
            for entry in workout.sortedEntries {
                if entries[entry.exerciseKey] == nil { order.append(entry.exerciseKey) }
                entries[entry.exerciseKey, default: []].append(entry)
            }
        }
        var exercises: [String: Exercise] = [:]
        for key in order { exercises[key] = context.exercise(key) }

        let lifts = order.compactMap { lift($0, entries: entries[$0]!.reversed(), exercise: exercises[$0]) }
        return Snapshot(lifts: lifts, records: newRecords(lifts), weeks: weeks(workouts, exercises, now: now, calendar: calendar))
    }

    func lift(_ key: String) -> Lift? {
        let entries = (try? context.fetch(FetchDescriptor<WorkoutEntry>(
            predicate: #Predicate { $0.exerciseKey == key && $0.finishedAt != nil }, sortBy: [SortDescriptor(\.finishedAt)]))) ?? []
        return lift(key, entries: entries, exercise: context.exercise(key))
    }

    private func finished() -> [Workout] {
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }, sortBy: [SortDescriptor(\.startedAt)])
        descriptor.relationshipKeyPathsForPrefetching = [\.entries]
        return (try? context.fetch(descriptor)) ?? []
    }

    /// - Parameter entries: oldest first.
    private func lift(_ key: String, entries: [WorkoutEntry], exercise: Exercise?) -> Lift? {
        guard let kind = exercise?.kind ?? entries.last?.kind else { return nil }
        // If you change how an exercise is logged, old numbers mean something else.
        let sessions = entries.filter { $0.kind == kind }.compactMap { entry -> Strength.Session? in
            let sets = entry.targetSets.filter(\.isDone)
            guard !sets.isEmpty, let workout = entry.workout else { return nil }
            return .init(id: entry.uuid, date: workout.startedAt,
                         sets: sets.map { .init(id: $0.uuid, weight: $0.weight, amount: $0.amount) }, bodyweight: workout.bodyweight)
        }
        let summary = Strength.summary(sessions, kind: kind)
        guard !summary.points.isEmpty else { return nil }
        // The same call the workout card uses, so both always agree.
        let plateau = exercise.flatMap { exercise in
            exercise.isHidden ? nil : WorkoutFlow(context: context).target(for: exercise, sets: 1, bodyweight: nil).plateau
        }
        let records = Records.find(in: sessions.map { .init(sets: $0.sets, bodyweight: $0.bodyweight) }, kind: kind)
        let bySession = sessions.map { ($0.id, $0.sets.flatMap { records[$0.id] ?? [] }) }.filter { !$0.1.isEmpty }
        return Lift(key: key, name: exercise?.name ?? entries.last?.exerciseName ?? "", summary: summary,
                    standing: Strength.standing(sessions, kind: kind), records: records,
                    sessionRecords: Dictionary(bySession, uniquingKeysWith: { first, _ in first }), plateau: plateau)
    }

    private func newRecords(_ lifts: [Lift]) -> [NewRecord] {
        var found: [NewRecord] = []
        for lift in lifts where !lift.records.isEmpty {
            for entry in WorkoutFlow(context: context).history(lift.key, limit: 200) {
                for set in entry.targetSets {
                    guard let kinds = lift.records[set.uuid], let workout = entry.workout else { continue }
                    found.append(.init(id: set.uuid, key: lift.key, name: lift.name,
                                       text: Format.set(weight: set.weight, amount: set.amount, kind: lift.kind) + ", "
                                           + kinds.map { $0.label(lift.kind) }.joined(separator: " and "),
                                       date: workout.startedAt))
                }
            }
        }
        return found.sorted { $0.date > $1.date }
    }

    private func weeks(_ workouts: [Workout], _ exercises: [String: Exercise], now: Date, calendar: Calendar) -> [Week] {
        guard let first = workouts.first else { return [] }
        let trained = Dictionary(uniqueKeysWithValues: HistoryStore.weeks(workouts, calendar: calendar).map { ($0.start, $0.workouts) })
        var weeks: [Week] = [], start = Days.weekStart(of: first.startedAt, calendar: calendar)
        let end = max(Days.weekStart(of: now, calendar: calendar), trained.keys.max() ?? start)
        while start <= end {
            var week = Week(start: start)
            let lifts = (trained[start] ?? []).flatMap(\.sortedEntries).map { entry in
                let exercise = exercises[entry.exerciseKey]
                return WeeklySets.Lift(key: entry.exerciseKey, name: exercise?.name ?? entry.exerciseName,
                                       primary: exercise?.primary ?? [], secondary: exercise?.secondary ?? [],
                                       sets: entry.workingSets.filter(\.isDone).count)
            }
            week.sets = lifts.reduce(0) { $0 + $1.sets }
            week.rows = WeeklySets.rows(lifts)
            for lift in lifts where lift.sets > 0 && lift.primary.isEmpty && lift.secondary.isEmpty && !week.unassigned.contains(lift.name) {
                week.unassigned.append(lift.name)
            }
            weeks.append(week)
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: start), next > start else { break }
            start = Days.weekStart(of: next, calendar: calendar)
        }
        return weeks
    }

    // MARK: CSV

    func csv(calendar: Calendar = .current) -> String {
        SetCSV.text(finished().flatMap { workout in
            workout.sortedEntries.flatMap { entry in
                let exercise = context.exercise(entry.exerciseKey)
                return entry.sortedSets.enumerated().filter(\.element.isDone).map { index, set in
                    SetCSV.Row(startedAt: workout.startedAt, workout: workout.name, exercise: entry.exerciseName, kind: entry.kind,
                               number: index + 1, type: set.type, weight: set.weight, amount: set.amount, repsLeft: set.repsLeft,
                               bodyweight: workout.bodyweight, primary: exercise?.primary ?? [], secondary: exercise?.secondary ?? [],
                               note: entry.notes)
                }
            }
        }, calendar: calendar)
    }
}

extension View {
    /// Runs when the screen appears and after every save, so its numbers are never out of date.
    func refreshesWithData(_ refresh: @escaping @MainActor () -> Void) -> some View {
        onAppear(perform: refresh)
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in refresh() }
    }
}
