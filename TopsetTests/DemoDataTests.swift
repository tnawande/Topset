#if DEBUG
import Foundation
import SwiftData
import Testing
@testable import Topset

/// The demo is used for the README and videos, so its story is pinned down here.
@MainActor struct DemoDataTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var flow: WorkoutFlow { WorkoutFlow(context: context) }

    init() throws {
        container = try Persistence.container(inMemory: true)
        try Catalogue.seed(container.mainContext)
        try StarterTemplates.seed(container.mainContext)
        DemoData.fill(container.mainContext)
    }

    private func finished(_ context: ModelContext? = nil) throws -> [Workout] {
        try (context ?? self.context).fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }, sortBy: [SortDescriptor(\.startedAt)]))
    }
    private func text(_ workouts: [Workout]) -> [String] {
        workouts.map { workout in
            "\(workout.startedAt) \(workout.name): " + workout.sortedEntries.map { "\($0.exerciseName) \($0.loggedText)" }.joined(separator: "; ")
        }
    }

    @Test func coversTenWeeksAndEveryExerciseExists() throws {
        let workouts = try finished()
        let first = try #require(workouts.first), last = try #require(workouts.last)
        let span = first.startedAt.distance(to: .now) / 86_400
        #expect((68...74).contains(span))
        #expect(workouts.filter { !$0.isRest }.count == 53)
        #expect(last.name == "Rest" && Days.ago(last.startedAt) == "Yesterday")
        for workout in workouts where !workout.isRest { #expect(workout.entries.count >= 4, "\(workout.name)") }
        #expect(workouts.allSatisfy { $0.entries.allSatisfy { !$0.sets.isEmpty } })
        #expect(Set(workouts.map { Calendar.current.startOfDay(for: $0.startedAt) }).count == workouts.count)
    }

    @Test func mainLiftGoesFrom135For8To135For9() throws {
        let lift = try #require(context.exercise(DemoData.mainLift))
        #expect(flow.history(lift.key, limit: 1).first?.loggedText == "135 × 8, 135 × 8, 135 × 8")
        let target = flow.target(for: lift, sets: 3, bodyweight: nil)
        #expect(target.weight == 135 && target.amounts == [9, 9, 9])
        let bar = try #require(lift.bar)
        #expect(PlateMath.guide(for: 135, bar: bar, sizes: PlateMath.usualSizes) == "35 bar + 45 + 5 per side = 135 lb")
    }

    @Test func onlyTheBenchIsStuck() {
        let stuck = ProgressStore(context: context).snapshot().lifts.filter { $0.plateau != nil }.map(\.name)
        #expect(stuck == ["Barbell Bench Press - Medium Grip"])
    }

    /// Hitting today's targets gives one record, on the main lift.
    @Test func todayEndsWithARecord() throws {
        let day = try #require(try context.fetch(FetchDescriptor<WorkoutTemplate>()).first { $0.name == "Chest / Back / Side Delt" })
        let workout = flow.start(day, bodyweight: DemoData.bodyweight)
        for set in workout.entries.flatMap(\.sets) { flow.log(set) }
        flow.finish(workout, updateTemplate: false)
        let records = HistoryStore(context: context).records(in: workout)
        let set = try #require(workout.sortedEntries.first?.sortedSets.first)
        #expect(records == [set.uuid: [.estimatedMax]])
    }

    @Test func isTheSameEveryTime() throws {
        let other = try Persistence.container(inMemory: true)
        try Catalogue.seed(other.mainContext)
        DemoData.fill(other.mainContext)
        #expect(try text(finished()) == text(finished(other.mainContext)))
    }
}
#endif
