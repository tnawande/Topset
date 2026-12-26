import Foundation
import SwiftData
import Testing
@testable import Topset

@MainActor struct HistoryTests {
    let container: ModelContainer
    let flow: WorkoutFlow
    let store: HistoryStore
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Persistence.container(inMemory: true)
        flow = WorkoutFlow(context: container.mainContext)
        store = HistoryStore(context: container.mainContext)
        for name in ["Bench", "Row"] { container.mainContext.insert(Exercise(key: name, name: name)) }
        for (order, name) in ["Push", "Pull"].enumerated() {
            let day = WorkoutTemplate(name: name, order: order)
            container.mainContext.insert(day)
            day.items = [TemplateItem(exerciseKey: "Bench", sets: 3, order: 0), TemplateItem(exerciseKey: "Row", sets: 1, order: 1)]
        }
        try container.mainContext.save()
    }

    private func day(_ name: String) -> WorkoutTemplate { try! context.fetch(FetchDescriptor<WorkoutTemplate>()).first { $0.name == name }! }
    private func bench(_ workout: Workout) -> WorkoutEntry { workout.sortedEntries.first { $0.exerciseKey == "Bench" }! }
    private func target() -> OverloadEngine.Target { flow.target(for: context.exercise("Bench")!, sets: 3, bodyweight: nil) }

    /// A finished workout that began `daysAgo` days ago.
    @discardableResult
    private func train(_ name: String = "Push", weight: Double, reps: [Int], daysAgo: Int) -> Workout {
        let workout = flow.start(day(name), bodyweight: nil)
        workout.startedAt = Date.now.addingTimeInterval(-86_400 * Double(daysAgo))
        for (set, amount) in zip(bench(workout).targetSets, reps) {
            flow.edit(set, weight: weight, amount: amount, repsLeft: nil)
            flow.log(set)
        }
        flow.finish(workout, updateTemplate: false)
        workout.endedAt = workout.startedAt.addingTimeInterval(3_600)
        workout.entries.forEach { $0.finishedAt = workout.endedAt }
        context.commit()
        return workout
    }

    // MARK: Editing

    @Test func editingASetMovesTheNextTarget() {
        let workout = train(weight: 135, reps: [12, 12, 11], daysAgo: 2)
        #expect(target().action == .addReps)
        store.edit(bench(workout).sortedSets[2], weight: 135, amount: 12, repsLeft: nil, type: .normal)
        #expect(target().action == .increase && target().weight == 140)
        // Making it a drop set takes it out of the target again.
        store.edit(bench(workout).sortedSets[2], weight: 135, amount: 12, repsLeft: nil, type: .drop)
        #expect(target().action == .addReps)
    }

    @Test func editingOneSetLeavesTheOthersAlone() {
        let workout = train(weight: 135, reps: [8, 8, 8], daysAgo: 2)
        store.edit(bench(workout).sortedSets[0], weight: 145, amount: 5, repsLeft: 1, type: .failure)
        #expect(bench(workout).sortedSets.map(\.weight) == [145, 135, 135])
        #expect(bench(workout).sortedSets[0].repsLeft == 1 && bench(workout).sortedSets[0].type == .failure)
    }

    // MARK: Deleting

    @Test func aDeletedSetCountsAsNeverPlanned() {
        let workout = train(weight: 135, reps: [12, 12, 4], daysAgo: 2)
        store.delete(bench(workout).sortedSets[2])
        #expect(bench(workout).sortedSets.map(\.order) == [0, 1] && bench(workout).plannedSets == 2)
        #expect(target().action == .increase)
    }

    @Test func deletingTheLastSetTakesTheExerciseThenTheWorkout() throws {
        let workout = train(weight: 135, reps: [8], daysAgo: 2)
        flow.addSet(to: bench(workout), type: .drop)
        #expect(!store.isLastSet(bench(workout).sortedSets[0]))
        store.delete(bench(workout).sortedSets[0])
        #expect(workout.entries.count == 1)
        #expect(store.isLastSet(bench(workout).sortedSets[0]))
        store.delete(bench(workout).sortedSets[0])
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<SetEntry>()) == 0)
    }

    @Test func deletingAWorkoutUndoesItsEffects() throws {
        let first = train(weight: 135, reps: [12, 12, 12], daysAgo: 9)
        train("Pull", weight: 140, reps: [8, 8, 8], daysAgo: 5)
        let latest = train(weight: 200, reps: [12, 12, 12], daysAgo: 2)
        #expect(target().weight == 205 && day("Push").lastUsed == latest.startedAt)
        store.delete(latest)
        #expect(target().weight == 140 && target().action == .addReps)
        // "Up next" goes back to what it was, too.
        #expect(day("Push").lastUsed == first.startedAt)
        store.delete(first)
        #expect(day("Push").lastUsed == nil && day("Pull").lastUsed != nil)
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 1)
    }

    @Test func aWorkoutInProgressGetsTheNewTargetUnlessYouStartedTheExercise() {
        let past = train(weight: 135, reps: [12, 12, 12], daysAgo: 2)
        let running = flow.start(day("Push"), bodyweight: nil)
        #expect(bench(running).targetWeight == 140)
        store.edit(bench(past).sortedSets[0], weight: 135, amount: 10, repsLeft: nil, type: .normal)
        #expect(bench(running).targetWeight == 135 && bench(running).sets.count == 3)

        flow.log(bench(running).sortedSets[0])
        store.delete(past)
        #expect(bench(running).targetWeight == 135 && bench(running).sortedSets[0].isDone)
    }

    // MARK: Records

    private func labels(_ workout: Workout) -> [[Records.Kind]] {
        let found = store.records(in: workout)
        return bench(workout).sortedSets.map { found[$0.uuid] ?? [] }
    }

    @Test func recordsFollowTheData() {
        let first = train(weight: 135, reps: [8, 8, 8], daysAgo: 9)
        let second = train(weight: 140, reps: [8, 9, 6], daysAgo: 5)
        let third = train(weight: 140, reps: [9, 9, 9], daysAgo: 2)
        #expect(labels(first) == [[], [], []])
        #expect(labels(second) == [[], [.heaviest, .estimatedMax], []])
        #expect(labels(third) == [[], [], []])

        // Without the second workout, the third one set those records.
        store.delete(second)
        #expect(labels(third) == [[.heaviest, .estimatedMax], [], []])
        store.edit(bench(first).sortedSets[1], weight: 150, amount: 8, repsLeft: nil, type: .normal)
        #expect(labels(third) == [[], [], []])
        // A drop set can't hold a record.
        store.edit(bench(first).sortedSets[1], weight: 150, amount: 8, repsLeft: nil, type: .drop)
        #expect(labels(third) == [[.heaviest, .estimatedMax], [], []])
    }

    private func find(_ kind: ExerciseKind, bodyweight: Double? = nil, _ sessions: [[(Double, Int)]]) -> [[Records.Kind]] {
        let sessions = sessions.map { Records.Session(sets: $0.map { .init(id: UUID(), weight: $0.0, amount: $0.1) }, bodyweight: bodyweight) }
        let found = Records.find(in: sessions, kind: kind)
        return sessions.last!.sets.map { found[$0.id] ?? [] }
    }

    @Test func recordsFitTheKindOfExercise() {
        // Less assistance is heavier work.
        #expect(find(.assisted, bodyweight: 180, [[(60, 8)], [(50, 8)]]) == [[.heaviest, .estimatedMax]])
        #expect(find(.assisted, bodyweight: 180, [[(50, 8)], [(60, 8)]]) == [[]])
        // Without a bodyweight there's no 1RM, so reps at the same weight or harder count.
        #expect(find(.bodyweight, [[(0, 10)], [(0, 9), (0, 12)]]) == [[], [.most]])
        #expect(find(.bodyweight, bodyweight: 160, [[(0, 10)], [(0, 11)]]) == [[.estimatedMax]])
        #expect(find(.timed, [[(0, 60)], [(0, 60)]]) == [[]])
        #expect(find(.timed, [[(0, 60)], [(0, 75)]]) == [[.most]])
        #expect(find(.weighted, [[(100, 8)], [(100, 9)]]) == [[.estimatedMax]])
        #expect(find(.weighted, [[], [(100, 9)]]) == [[]])
    }

    // MARK: List

    @Test func weeksAddUpWorkingSetsWithoutWarmups() {
        let recent = train(weight: 135, reps: [8, 8, 8], daysAgo: 0)
        flow.addSet(to: bench(recent), type: .warmup)
        flow.addSet(to: bench(recent), type: .drop)
        recent.entries.flatMap(\.sets).forEach { $0.isDone = true }
        let old = train(weight: 135, reps: [8, 8], daysAgo: 30)
        let weeks = HistoryStore.weeks([recent, old])
        #expect(weeks.map(\.workingSets) == [4, 2])
        #expect(Days.weekTitle(weeks[0].start) == "This week")
    }

    @Test func durationsRead() {
        #expect([20, 748, 3_600, 3_863].map(Format.duration) == ["Under 1 min", "12 min", "1 hr", "1 hr 4 min"])
    }
}
