import Foundation
import SwiftData
import Testing
@testable import Topset

struct PlateMathTests {
    private let usual = PlateMath.usualSizes
    private func plates(_ total: Double, bar: Double, sizes: [Double]? = nil) -> [Double]? {
        PlateMath.load(for: total, bar: bar, sizes: sizes ?? usual)?.plates
    }

    /// The example from the gym: a 35 lb Smith bar with a 45 and a 5 on each side.
    @Test func aSmithBarWithA45AndA5Is135() {
        #expect(PlateMath.total(bar: 35, plates: [45, 5]) == 135)
        #expect(plates(135, bar: 35) == [45, 5])
        let smith = PlateMath.Bar(weight: 35)
        #expect(PlateMath.text(smith, plates: [45, 5]) == "35 bar + 45 + 5 per side = 135 lb")
        #expect(PlateMath.guide(for: 135, bar: smith, sizes: usual) == "35 bar + 45 + 5 per side = 135 lb")
    }

    @Test func heavyPlatesGoOnFirst() {
        #expect(plates(135, bar: 45) == [45])
        #expect(plates(225, bar: 45) == [45, 45])
        #expect(plates(185, bar: 45) == [45, 25])
        #expect(plates(137.5 + 12.5, bar: 45) == [45, 5, 2.5])
        #expect(plates(45, bar: 45) == [])
        #expect(plates(90, bar: 0) == [45])
    }

    @Test func onlyUsesThePlatesYouHave() {
        #expect(plates(115, bar: 45) == [35])
        #expect(plates(115, bar: 45, sizes: [45, 25, 10, 5, 2.5]) == [25, 10])
        // Taking a 25 here would leave 5 that can't be made.
        #expect(plates(60, bar: 0, sizes: [25, 10]) == [10, 10, 10])
        #expect(plates(135, bar: 45, sizes: []) == [])
    }

    @Test func picksTheClosestWhenTheExactWeightCannotBeMade() {
        #expect(PlateMath.load(for: 137.5, bar: 45, sizes: usual) == .init(plates: [45], total: 135))
        #expect(PlateMath.load(for: 137.5, bar: 45, sizes: PlateMath.allSizes) == .init(plates: [45, 1.25], total: 137.5))
        #expect(PlateMath.load(for: 139, bar: 45, sizes: usual)?.total == 140)
        #expect(PlateMath.guide(for: 137.5, bar: .init(weight: 45), sizes: usual) == "Closest with your plates: 45 bar + 45 per side = 135 lb")
    }

    @Test func saysWhenItIsLighterThanTheBar() {
        #expect(PlateMath.load(for: 20, bar: 45, sizes: usual) == nil)
        #expect(PlateMath.guide(for: 20, bar: .init(weight: 45), sizes: usual) == "20 lb is lighter than the 45 lb bar.")
        #expect(PlateMath.guide(for: 45, bar: .init(weight: 45), sizes: usual) == "Just the 45 lb bar")
        #expect(PlateMath.text(.init(weight: 75, noun: "machine"), plates: [45, 45]) == "75 machine + 45 + 45 per side = 255 lb")
        #expect(PlateMath.text(.init(weight: 0, noun: "machine"), plates: [25]) == "25 per side = 50 lb")
    }

    /// Every weight a bar can hold comes back as the same weight.
    @Test(arguments: [0, 35, 45, 17.5]) func everyLoadableWeightIsExact(_ bar: Double) {
        for step in 0...200 {
            let total = bar + Double(step) * 5
            #expect(PlateMath.load(for: total, bar: bar, sizes: usual)?.total == total)
        }
    }

    @Test func thePlateSettingIsReadBack() {
        #expect(PlateMath.decode(PlateMath.settingDefault) == usual)
        #expect(PlateMath.decode(PlateMath.encode([2.5, 45])) == [45, 2.5])
        #expect(PlateMath.decode("nonsense,,7,45") == [45])
    }
}

@MainActor struct StartingWeightTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private var flow: WorkoutFlow { WorkoutFlow(context: context) }

    init() throws {
        container = try Persistence.container(inMemory: true)
        try Catalogue.seed(container.mainContext)
    }

    @Test func barbellsAre45AndSmithMachines35UntilYouSayOtherwise() throws {
        let squat = try #require(context.exercise("Barbell_Squat")), smith = try #require(context.exercise("Smith_Machine_Incline_Bench_Press"))
        #expect(squat.bar == .init(weight: 45))
        #expect(smith.bar == .init(weight: 35))
        #expect(context.exercise("Leg_Press")?.bar == nil)
        #expect(context.exercise("Pullups")?.bar == nil)

        smith.startingWeight = 20
        let press = try #require(context.exercise("Leg_Press"))
        press.plateLoaded = true
        #expect(smith.bar?.weight == 20)
        #expect(press.bar == .init(weight: 0, noun: "machine"))
        press.startingWeight = 118
        #expect(press.bar == .init(weight: 118, noun: "machine"))
        // Your settings outlive the bundled list being loaded again, and a fixed barbell can opt out.
        try Catalogue.seed(context)
        #expect(smith.bar?.weight == 20)
        squat.plateLoaded = false
        #expect(squat.bar == nil)
    }

    @Test func changingTheStartingWeightLeavesPastWorkoutsAlone() throws {
        let smith = try #require(context.exercise("Smith_Machine_Incline_Bench_Press"))
        let workout = flow.start(nil, bodyweight: 160)
        let entry = flow.add(smith, to: workout, sets: 2)
        for set in entry.sortedSets {
            flow.edit(set, weight: PlateMath.total(bar: 35, plates: [45, 5]), amount: 8, repsLeft: 2)
            flow.log(set)
        }
        flow.finish(workout, updateTemplate: false)
        let store = BackupStore(context: context)
        let before = try store.snapshot(bodyweight: 160).workouts
        let target = flow.target(for: smith, sets: 2, bodyweight: 160)

        for weight in [45.0, 0, 20] {
            smith.startingWeight = weight
            context.commit()
            #expect(try store.snapshot(bodyweight: 160).workouts == before)
            #expect(before.flatMap(\.entries).flatMap(\.sets).map(\.weight) == [135, 135])
            #expect(flow.target(for: smith, sets: 2, bodyweight: 160) == target)
        }
        // Only the plates for the same total change.
        #expect(PlateMath.load(for: 135, bar: try #require(smith.bar).weight, sizes: PlateMath.usualSizes)?.plates == [45, 10, 2.5])
    }

    @Test func startingWeightsAreInTheBackup() throws {
        let smith = try #require(context.exercise("Smith_Machine_Squat"))
        (smith.startingWeight, smith.plateLoaded) = (27.5, true)
        let store = BackupStore(context: context)
        let backup = try Backup.decode(store.snapshot(bodyweight: 0).encoded())
        (smith.startingWeight, smith.plateLoaded) = (45, false)
        var restoring = store
        restoring.undoFile = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        try restoring.restore(backup, currentBodyweight: 0)
        #expect(context.exercise("Smith_Machine_Squat")?.bar == .init(weight: 27.5))
    }

    /// A backup from before starting weights existed still opens.
    @Test func olderBackupsOpen() throws {
        let old = try Backup.decode(Data(contentsOf: MigrationTests.fixture(2, "json")))
        #expect(old.exercises.allSatisfy { $0.startingWeight == nil && $0.plateLoaded == nil })
    }
}

@MainActor struct FirstSessionTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private var flow: WorkoutFlow { WorkoutFlow(context: context) }
    init() throws { container = try Persistence.container(inMemory: true) }

    private func exercise(_ kind: ExerciseKind) -> Exercise {
        let exercise = Exercise(key: kind.rawValue, name: kind.rawValue)
        exercise.kind = kind
        context.insert(exercise)
        return exercise
    }

    @Test(arguments: ExerciseKind.allCases) func suggestsNothing(_ kind: ExerciseKind) {
        let entry = flow.add(exercise(kind), to: flow.start(nil, bodyweight: nil))
        #expect(entry.targetReason == "First time. Log what you do and targets start next session.")
        #expect(entry.targetWeight == nil && entry.targetAmounts == [0, 0, 0])
        #expect(entry.sortedSets.allSatisfy { $0.weight == 0 && $0.amount == 0 && entry.missing(in: $0) != nil })
        flow.addSet(to: entry)
        flow.addSet(to: entry, type: .drop)
        #expect(entry.sets.count == 5 && entry.sets.allSatisfy { $0.amount == 0 })
    }

    @Test func saysWhatIsStillMissing() {
        let workout = flow.start(nil, bodyweight: nil)
        let bar = flow.add(exercise(.weighted), to: workout), pullup = flow.add(exercise(.bodyweight), to: workout)
        let assisted = flow.add(exercise(.assisted), to: workout), plank = flow.add(exercise(.timed), to: workout)
        #expect(bar.missing(weight: 0, amount: 0) == "weight and reps")
        #expect(bar.missing(weight: 135, amount: 0) == "reps")
        #expect(bar.missing(weight: 0, amount: 8) == "weight")
        #expect(bar.missing(weight: 135, amount: 8) == nil)
        #expect(pullup.missing(weight: 0, amount: 0) == "reps")
        #expect(assisted.missing(weight: 0, amount: 0) == "assistance and reps")
        #expect(plank.missing(weight: 0, amount: 0) == "seconds")
    }

    @Test func laterSetsStartFromWhatYouJustDid() {
        let entry = flow.add(exercise(.weighted), to: flow.start(nil, bodyweight: nil))
        let sets = entry.sortedSets
        flow.edit(sets[2], weight: 95, amount: 12, repsLeft: nil)
        flow.edit(sets[0], weight: 125, amount: 9, repsLeft: nil)
        flow.log(sets[0])
        #expect(sets[1].weight == 125 && sets[1].amount == 9 && !sets[1].isDone)
        // What you typed yourself is never replaced.
        #expect(sets[2].weight == 95 && sets[2].amount == 12)
    }

    @Test func theNextSessionBuildsOnWhatWasLogged() {
        let bench = exercise(.weighted)
        let first = flow.start(nil, bodyweight: nil), entry = flow.add(bench, to: first)
        for (set, reps) in zip(entry.sortedSets, [10, 9, 9]) {
            flow.edit(set, weight: 135, amount: reps, repsLeft: nil)
            flow.log(set)
        }
        flow.finish(first, updateTemplate: false)
        let next = flow.add(bench, to: flow.start(nil, bodyweight: nil))
        #expect(next.targetWeight == 135 && next.targetAmounts == [10, 10, 9])
        #expect(next.targetReason.hasPrefix("Last time: 10, 9, 9 at 135 lb."))
    }

    @Test func warmupsAreOfferedOnlyWhenTurnedOn() {
        #expect(!SetType.choices(warmups: false, for: .normal).contains(.warmup))
        #expect(SetType.choices(warmups: false, for: .warmup).contains(.warmup))
        #expect(SetType.choices(warmups: true, for: .normal) == SetType.allCases)
    }
}
