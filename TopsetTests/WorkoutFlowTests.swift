import Foundation
import SwiftData
import Testing
@testable import Topset

@MainActor struct WorkoutFlowTests {
    let container: ModelContainer
    let flow: WorkoutFlow
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Persistence.container(inMemory: true)
        flow = WorkoutFlow(context: container.mainContext)
        for name in ["Bench", "Row", "Curl", "Squat"] {
            let exercise = Exercise(key: name, name: name)
            container.mainContext.insert(exercise)
        }
        let template = WorkoutTemplate(name: "Day", order: 0)
        container.mainContext.insert(template)
        template.items = [TemplateItem(exerciseKey: "Bench", sets: 3, order: 0), TemplateItem(exerciseKey: "Row", sets: 2, order: 1)]
        try container.mainContext.save()
    }

    private var template: WorkoutTemplate { try! context.fetch(FetchDescriptor<WorkoutTemplate>())[0] }
    private func names(_ workout: Workout) -> [String] { workout.sortedEntries.map(\.exerciseKey) }

    /// Runs a whole workout, logging every working set of the first exercise.
    private func train(weight: Double, reps: [Int], left: Int? = nil) {
        let workout = flow.start(template, bodyweight: nil)
        for (set, amount) in zip(workout.sortedEntries[0].workingSets, reps) {
            flow.edit(set, weight: weight, amount: amount, repsLeft: left)
            flow.log(set)
        }
        flow.finish(workout, updateTemplate: false)
    }

    @Test func templateBuildsTheWorkout() {
        let workout = flow.start(template, bodyweight: nil)
        #expect(names(workout) == ["Bench", "Row"])
        #expect(workout.sortedEntries.map { $0.sets.count } == [3, 2])
        #expect(workout.entries.allSatisfy { !$0.targetReason.isEmpty })
    }

    @Test func firstAssistedSetAsksForAssistance() throws {
        let bench = try #require(context.exercise("Bench"))
        bench.kind = .assisted
        bench.low = 6; bench.high = 8
        let first = flow.start(template, bodyweight: nil).sortedEntries[0]
        #expect(first.needsWeight(0) && !first.needsWeight(5))
        flow.discard(try #require(flow.active()))
        train(weight: 5, reps: [8, 8, 8])
        // Earned the last step: zero assistance is now a real target.
        let next = flow.start(template, bodyweight: nil).sortedEntries[0]
        #expect(next.targetWeight == 0 && !next.needsWeight(0))
    }

    @Test func onlyOneWorkoutRunsAtOnce() {
        #expect(flow.start(template, bodyweight: nil) === flow.start(nil, bodyweight: nil))
    }

    @Test func nextSessionIsPrefilledFromTheLast() throws {
        train(weight: 135, reps: [12, 12, 12])
        let entry = flow.start(template, bodyweight: nil).sortedEntries[0]
        #expect(entry.workingSets.map(\.weight) == [140, 140, 140])
        #expect(entry.workingSets.map(\.amount) == [8, 8, 8])
    }

    @Test func unfinishedSetsBlockTheIncrease() {
        train(weight: 135, reps: [12, 12])
        let entry = flow.start(template, bodyweight: nil).sortedEntries[0]
        #expect(entry.workingSets.first?.weight == 135)
        #expect(entry.targetReason.contains("2 of 3"))
    }

    @Test func warmupsNeverReachTheEngine() {
        let workout = flow.start(template, bodyweight: nil)
        let bench = workout.sortedEntries[0]
        flow.edit(bench.workingSets[0], weight: 135, amount: 10, repsLeft: nil)
        flow.addSet(to: bench, type: .warmup)
        #expect(bench.sortedSets[0].type == .warmup)
        #expect(bench.sortedSets[0].weight == 70)
        bench.sortedSets.forEach(flow.log)
        flow.finish(workout, updateTemplate: false)
        #expect(flow.history("Bench")[0].session.sets.count == 3)
    }

    @Test func dropSetsNeverReachTheEngineButCountAsVolume() {
        let bench = flow.start(template, bodyweight: nil).sortedEntries[0]
        for set in bench.targetSets { flow.edit(set, weight: 135, amount: 12, repsLeft: nil) }
        flow.addSet(to: bench, type: .drop)
        let drop = bench.sortedSets[3]
        #expect(drop.type == .drop && drop.weight == 110)
        flow.edit(drop, weight: 95, amount: 6, repsLeft: nil)
        bench.sortedSets.forEach(flow.log)
        flow.finish(bench.workout!, updateTemplate: false)

        let past = flow.history("Bench")[0]
        #expect(past.session.sets.count == 3 && past.session.plannedSets == 3)
        #expect(past.workingSets.count == 4)
        // The light, short drop set must not block the increase the straight sets earned.
        let next = flow.start(template, bodyweight: nil).sortedEntries[0]
        #expect(next.targetWeight == 140)
        #expect(next.targetSets.count == 3)
    }

    @Test func aHeavierDropSetCannotRaiseTheTarget() {
        let bench = flow.start(template, bodyweight: nil).sortedEntries[0]
        for set in bench.targetSets { flow.edit(set, weight: 100, amount: 9, repsLeft: nil) }
        flow.addSet(to: bench, type: .drop)
        flow.edit(bench.sortedSets[3], weight: 200, amount: 12, repsLeft: nil)
        bench.sortedSets.forEach(flow.log)
        flow.finish(bench.workout!, updateTemplate: false)
        #expect(flow.start(template, bodyweight: nil).sortedEntries[0].targetWeight == 100)
    }

    @Test func failureSetsCountAndMeanNothingLeft() {
        let bench = flow.start(template, bodyweight: nil).sortedEntries[0]
        for set in bench.targetSets {
            flow.edit(set, weight: 135, amount: 12, repsLeft: 3)
            flow.setType(set, .failure)
            flow.log(set)
        }
        flow.finish(bench.workout!, updateTemplate: false)
        let next = flow.start(template, bodyweight: nil).sortedEntries[0]
        #expect(next.targetAction == "repeatWeight" && next.targetWeight == 135)
    }

    @Test func newStraightSetsGoBeforeDropSets() {
        let bench = flow.start(template, bodyweight: nil).sortedEntries[0]
        flow.addSet(to: bench, type: .drop)
        flow.addSet(to: bench)
        flow.addSet(to: bench, type: .warmup)
        #expect(bench.sortedSets.map(\.type) == [.warmup, .normal, .normal, .normal, .normal, .drop])
        #expect(flow.differsFromTemplate(bench.workout!))
    }

    @Test func dropSetsDoNotChangeTheTemplate() {
        let workout = flow.start(template, bodyweight: nil)
        flow.addSet(to: workout.sortedEntries[0], type: .drop)
        #expect(!flow.differsFromTemplate(workout))
    }

    @Test func setTypesDecideWhatCounts() {
        #expect(SetType.allCases.filter(\.countsTowardTarget) == [.normal, .failure])
        #expect(SetType.allCases.filter(\.countsTowardVolume) == [.normal, .drop, .failure])
    }

    @Test func newWeightCarriesToLaterSetsOnly() {
        let bench = flow.start(template, bodyweight: nil).sortedEntries[0]
        let sets = bench.workingSets
        flow.edit(sets[0], weight: 100, amount: 8, repsLeft: nil)
        #expect(sets.map(\.weight) == [100, 100, 100])
        flow.log(sets[0])
        flow.edit(sets[1], weight: 95, amount: 8, repsLeft: nil)
        #expect(sets.map(\.weight) == [100, 95, 95])
    }

    @Test func addSwapMoveRemove() throws {
        let workout = flow.start(template, bodyweight: nil)
        flow.add(try #require(context.exercise("Curl")), to: workout)
        #expect(names(workout) == ["Bench", "Row", "Curl"])
        flow.move(workout, from: [2], to: 0)
        #expect(names(workout) == ["Curl", "Bench", "Row"])
        flow.move(workout, from: [0], to: 3)
        #expect(names(workout) == ["Bench", "Row", "Curl"])
        flow.swap(workout.sortedEntries[1], for: try #require(context.exercise("Squat")))
        #expect(names(workout) == ["Bench", "Squat", "Curl"])
        flow.remove(workout.sortedEntries[0])
        #expect(names(workout) == ["Squat", "Curl"])
        #expect(workout.sortedEntries.map(\.order) == [0, 1])
    }

    @Test func swappingMidExerciseKeepsLoggedSets() throws {
        let workout = flow.start(template, bodyweight: nil)
        let bench = workout.sortedEntries[0]
        flow.edit(bench.workingSets[0], weight: 135, amount: 12, repsLeft: nil)
        flow.log(bench.workingSets[0])
        flow.swap(bench, for: try #require(context.exercise("Squat")))
        #expect(names(workout) == ["Bench", "Squat", "Row"])
        #expect(workout.sortedEntries[0].sets.count == 1)
        #expect(workout.sortedEntries[1].sets.count == 2)
        flow.finish(workout, updateTemplate: false)
        #expect(flow.history("Bench")[0].session.plannedSets == 3)
    }

    @Test func templateChangesOnlyWhenAsked() throws {
        var workout = flow.start(template, bodyweight: nil)
        #expect(!flow.differsFromTemplate(workout))
        flow.add(try #require(context.exercise("Curl")), to: workout)
        #expect(flow.differsFromTemplate(workout))
        workout.entries.flatMap(\.sets).forEach(flow.log)
        flow.finish(workout, updateTemplate: false)
        #expect(template.items.count == 2)

        workout = flow.start(template, bodyweight: nil)
        flow.add(try #require(context.exercise("Curl")), to: workout)
        workout.entries.flatMap(\.sets).forEach(flow.log)
        flow.finish(workout, updateTemplate: true)
        #expect(template.sortedItems.map(\.exerciseKey) == ["Bench", "Row", "Curl"])
        #expect(try context.fetchCount(FetchDescriptor<TemplateItem>()) == 3)
    }

    @Test func finishingDropsUnloggedWork() throws {
        train(weight: 100, reps: [8])
        let workout = try #require(try context.fetch(FetchDescriptor<Workout>()).first)
        #expect(names(workout) == ["Bench"])
        #expect(workout.entries[0].sets.count == 1)
        #expect(flow.active() == nil)
        #expect(try context.fetchCount(FetchDescriptor<SetEntry>()) == 1)
    }

    @Test func discardRemovesEverything() throws {
        flow.discard(flow.start(template, bodyweight: nil))
        #expect(try context.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<WorkoutEntry>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<SetEntry>()) == 0)
    }

    @Test func plateauOffersDeloadAndNewRange() {
        for _ in 0..<4 { train(weight: 140, reps: [9, 8, 8]) }
        let workout = flow.start(template, bodyweight: nil)
        let bench = workout.sortedEntries[0]
        #expect(bench.plateauSessions == 3)
        flow.takeNewRange(bench)
        #expect(context.exercise("Bench")?.high == 8)
        #expect(bench.workingSets.map(\.weight) == [145, 145, 145])
        #expect(bench.workingSets.map(\.amount) == [5, 5, 5])
        #expect(bench.plateauSessions == 0)
    }

    @Test func higherRangePicksALighterWeight() throws {
        let bench = try #require(context.exercise("Bench"))
        bench.low = 5; bench.high = 8
        for _ in 0..<4 { train(weight: 185, reps: [6, 6, 5]) }
        let entry = flow.start(template, bodyweight: nil).sortedEntries[0]
        #expect(entry.plateauLow == 8 && entry.plateauHigh == 12)
        flow.takeNewRange(entry)
        // 185 x 6 is a 222 lb 1RM: 175 is the heaviest step that still predicts 8 reps.
        #expect(entry.workingSets.map(\.weight) == [175, 175, 175])
        #expect(entry.targetReason.hasPrefix("New range: 8–12 reps. 175 lb"))
    }

    @Test func deloadLightensRemainingSets() {
        for _ in 0..<4 { train(weight: 140, reps: [9, 8, 8]) }
        let bench = flow.start(template, bodyweight: nil).sortedEntries[0]
        flow.deload(bench)
        #expect(bench.workingSets.map(\.weight) == [125, 125, 125])
        #expect(bench.targetReason.contains("140 lb"))
    }

    @Test func changingHowAnExerciseIsLoggedIgnoresOldNumbers() {
        train(weight: 135, reps: [12, 12, 12])
        context.exercise("Bench")?.kind = .dumbbell
        #expect(flow.start(template, bodyweight: nil).sortedEntries[0].targetWeight == nil)
    }

    /// Simulates the app being killed: nothing but what reached the disk survives.
    @Test func inProgressWorkoutSurvivesOnDisk() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")

        let first = try Persistence.container(url: url)
        let firstFlow = WorkoutFlow(context: first.mainContext)
        let bench = Exercise(key: "Bench", name: "Bench")
        first.mainContext.insert(bench)
        let running = firstFlow.start(nil, bodyweight: 180)
        let entry = firstFlow.add(bench, to: running)
        firstFlow.edit(entry.workingSets[0], weight: 185, amount: 9, repsLeft: 2)
        firstFlow.log(entry.workingSets[0])

        let second = try Persistence.container(url: url)
        let restored = try #require(WorkoutFlow(context: second.mainContext).active())
        let set = try #require(restored.sortedEntries.first?.workingSets.first)
        #expect(set.isDone && set.weight == 185 && set.amount == 9 && set.repsLeft == 2)
        #expect(restored.sortedEntries[0].nextSet?.weight == 185)
        #expect(restored.bodyweight == 180)
    }

    @Test func starterDaysUseRealExercises() throws {
        let keys = Set(try Catalogue.load().map(\.id))
        for day in StarterTemplates.days { #expect(day.items.allSatisfy { keys.contains($0.key) }) }
        #expect(StarterTemplates.days.map(\.name) == ["Chest / Bis", "Back / Tris", "Legs", "Chest / Back", "Arms", "Rest"])
    }

    @Test func numbersParseInEitherRegion() {
        #expect(NumberField.parse("2.5") == 2.5)
        #expect(NumberField.parse("2,5") == 2.5)
        #expect(NumberField.parse("١٣٢٫٥") == 132.5)
        #expect(NumberField.parse("") == nil)
        #expect(NumberField.parse("99999") == nil)
    }
}
