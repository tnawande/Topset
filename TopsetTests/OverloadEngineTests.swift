import Testing
@testable import Topset

private typealias Engine = OverloadEngine

/// Shorthand: `session(135, 12, 12, 12)`. `left` applies the same reps-in-the-tank to every set.
private func session(_ weight: Double, _ amounts: Int..., left: Int? = nil, planned: Int = 0, bodyweight: Double? = nil) -> Engine.Session {
    .init(sets: amounts.map { .init(weight: weight, amount: $0, repsLeft: left) }, plannedSets: planned, bodyweight: bodyweight)
}

private func settings(_ kind: ExerciseKind = .weighted, _ low: Int = 8, _ high: Int = 12, step: Double = 5) -> Engine.Settings {
    .init(kind: kind, low: low, high: high, increment: step)
}

/// Sessions are written oldest first, the way they happen.
private func next(_ sessions: Engine.Session..., with settings: Engine.Settings = settings(), sets: Int = 3, bodyweight: Double? = nil) -> Engine.Target {
    Engine.nextTarget(history: sessions.reversed(), settings: settings, setCount: sets, bodyweight: bodyweight)
}

struct EstimatedMaxTests {
    @Test func epley() {
        #expect(Engine.epley(load: 135, reps: 12)! == 189)
        #expect(Engine.epley(load: 225, reps: 1)! == 225)
        #expect(Engine.epley(load: 0, reps: 10) == nil)
        #expect(Engine.epley(load: 100, reps: 0) == nil)
    }

    @Test func predictionReversesEpley() {
        #expect(Engine.predictedReps(oneRepMax: 189, load: 135) == 12)
        #expect(Engine.predictedReps(oneRepMax: 189, load: 140) == 10)
        #expect(Engine.predictedReps(oneRepMax: 100, load: 200) == 0)
    }

    @Test func bodyweightLiftsNeedBodyweight() {
        let set = Engine.SetResult(weight: 25, amount: 6)
        #expect(Engine.oneRepMax(set, kind: .bodyweight, bodyweight: nil) == nil)
        #expect(Engine.oneRepMax(set, kind: .bodyweight, bodyweight: 175)! == 240)
        #expect(Engine.oneRepMax(set, kind: .assisted, bodyweight: 175)! == 180)
        #expect(Engine.oneRepMax(set, kind: .timed, bodyweight: 175) == nil)
    }
}

struct DoubleProgressionTests {
    @Test func firstSessionSuggestsNothing() {
        let target = next()
        #expect(target.action == .start)
        #expect(target.weight == nil)
        #expect(target.amounts == [0, 0, 0])
        #expect(target.reason == "First time. Log what you do and targets start next session.")
    }

    @Test func addsOneRepToTheWeakestSet() {
        let target = next(session(135, 10, 9, 8))
        #expect(target.action == .addReps)
        #expect(target.weight == 135)
        #expect(target.amounts == [10, 9, 9])
        #expect(target.reason.contains("10, 9, 8"))
    }

    @Test func oneSetShortOfTheTopKeepsTheWeight() {
        let target = next(session(135, 12, 12, 11))
        #expect(target.weight == 135)
        #expect(target.amounts == [12, 12, 12])
    }

    @Test func allSetsAtTheTopAddsOneIncrement() {
        let target = next(session(135, 12, 12, 12))
        #expect(target.action == .increase)
        #expect(target.weight == 140)
        #expect(target.amounts == [8, 8, 8])
        #expect(target.reason == "All 3 sets hit 12 reps at 135 lb, so add 5 lb and start again at 8 reps.")
    }

    @Test func usesTheExercisesOwnIncrement() {
        #expect(next(session(50, 12, 12), with: settings(step: 2.5), sets: 2).weight == 52.5)
    }

    @Test func unfinishedOrLighterSetsDoNotEarnAnIncrease() {
        let cutShort = next(session(135, 12, planned: 3))
        #expect(cutShort.action == .addReps)
        #expect(cutShort.weight == 135)
        #expect(cutShort.reason.contains("1 of 3"))

        let dropped = Engine.Session(sets: [.init(weight: 140, amount: 12), .init(weight: 130, amount: 12)])
        let target = next(dropped, sets: 2)
        #expect(target.weight == 140)
        #expect(target.amounts == [12, 9])
        #expect(target.reason.contains("Only 1 of 2"))
    }

    @Test func setCountCanChange() {
        #expect(next(session(135, 10, 9), sets: 4).amounts.count == 4)
        #expect(next(session(135, 10, 9, 8), sets: 1).amounts == [11])
    }

    @Test func repsAboveTheRangeAreNeverLowered() {
        #expect(next(session(135, 15, 12, 10)).amounts == [15, 12, 11])
    }
}

struct EffortTests {
    @Test func effortIsOptional() {
        #expect(next(session(135, 12, 12, 12)).action == .increase)
        #expect(next(session(135, 10, 9, 8)).action == .addReps)
    }

    @Test func partlyLoggedEffortIsIgnored() {
        var last = session(200, 12, 12, 12, left: 4)
        last.sets[1].repsLeft = nil
        let target = next(last)
        #expect(target.action == .increase)
        #expect(target.weight == 205)
    }

    @Test func doubleJumpWhenOneRepMaxAgrees() {
        // 200 x 12 is a 280 lb 1RM, which predicts 10 reps at 210.
        let target = next(session(200, 12, 12, 12, left: 3))
        #expect(target.action == .doubleIncrease)
        #expect(target.weight == 210)
        #expect(target.reason.contains("280 lb"))
    }

    @Test func singleJumpWhenDoubleWouldLeaveTheRange() {
        // 40 x 12 is a 56 lb 1RM: 50 lb predicts only 3 reps.
        let target = next(session(40, 12, 12, 12, left: 4))
        #expect(target.action == .increase)
        #expect(target.weight == 45)
        #expect(target.reason.contains("double jump would drop you"))
    }

    @Test func doubleJumpBoundary() {
        // 100 x 12 is a 140 lb 1RM: 110 predicts 8 reps, the very bottom of the range.
        #expect(next(session(100, 12, 12, left: 3), sets: 2).weight == 110)
        #expect(next(session(100, 12, 12, left: 3), with: settings(.weighted, 9, 12), sets: 2).weight == 105)
        #expect(next(session(100, 12, 12, left: 2), sets: 2).weight == 105)
    }

    @Test func noDoubleJumpWithoutAnEstimate() {
        #expect(next(session(25, 10, 10, left: 3), with: settings(.bodyweight, 6, 10), sets: 2).weight == 30)
        #expect(next(session(25, 10, 10, left: 3, bodyweight: 175), with: settings(.bodyweight, 6, 10), sets: 2).weight == 35)
    }

    @Test func failureOnEverySetRepeatsOnceOnly() {
        let grind = session(135, 12, 12, 12, left: 0)
        let first = next(grind)
        #expect(first.action == .repeatWeight)
        #expect(first.weight == 135)
        #expect(next(grind, grind).weight == 140)
    }

    @Test func easySetsEarnARepEach() {
        #expect(next(session(135, 10, 9, 8, left: 2)).amounts == [11, 10, 9])
        #expect(next(session(135, 12, 9, 8, left: 3)).amounts == [12, 10, 9])
        #expect(next(session(135, 10, 9, 8, left: 1)).amounts == [10, 9, 9])
    }
}

struct TooHeavyTests {
    @Test func oneMissHoldsTwoMissesDrop() {
        #expect(next(session(140, 6, 5, 5)).weight == 140)
        let target = next(session(140, 7, 5, 5), session(140, 7, 6, 5))
        #expect(target.action == .reduce)
        #expect(target.weight == 135)
        #expect(target.amounts == [8, 8, 8])
    }

    @Test func dropsFurtherWhenFarOutOfRange() {
        // 200 x 4 is a 227 lb 1RM: 8 reps needs about 179.
        #expect(next(session(200, 4, 3), session(200, 4, 3), sets: 2).weight == 175)
    }

    @Test func aBestSetInRangeIsNotAMiss() {
        #expect(next(session(140, 8, 7, 6), session(140, 8, 7, 6)).action == .addReps)
    }

    @Test func missesAtDifferentWeightsDoNotAddUp() {
        #expect(next(session(145, 6, 6, 5), session(140, 7, 6, 5)).action == .addReps)
    }
}

struct PlateauTests {
    @Test func weightIncreaseIsProgress() {
        // 135 x 12 to 140 x 8 lowers estimated 1RM (189 to 177) but is exactly what the plan asked for.
        let before = session(135, 12, 12, 12), after = session(140, 8, 8, 8)
        #expect(Engine.flatSessions([after, before], kind: .weighted) == 0)
        let target = next(before, after)
        #expect(target.plateau == nil)
        #expect(target.weight == 140)
        #expect(target.action == .addReps)
    }

    @Test func threeFlatSessionsRaiseTheFlag() {
        let flat = session(140, 9, 8, 8)
        #expect(next(flat, flat, flat).plateau == nil)
        let plateau = next(flat, flat, flat, flat).plateau
        #expect(plateau?.flatSessions == 3)
        #expect(plateau?.deloadWeight == 125)
        #expect(plateau?.newLow == 5 && plateau?.newHigh == 8)
    }

    @Test func weightChangeRestartsTheCount() {
        let old = session(135, 10, 10, 10), new = session(140, 8, 8, 8)
        #expect(next(old, old, old, new).plateau == nil)
        #expect(next(old, old, old, new, new, new).plateau == nil)
        #expect(next(old, old, old, new, new, new, new).plateau?.flatSessions == 3)
    }

    @Test func droppingTheWeightAlsoRestartsTheCount() {
        let stuck = session(140, 9, 8, 8)
        #expect(Engine.flatSessions([session(125, 10, 10, 10), stuck, stuck, stuck, stuck], kind: .weighted) == 0)
    }

    @Test func returningToAnOldWeightStartsFresh() {
        let heavy = session(140, 9, 8, 8), light = session(125, 12, 12, 12)
        #expect(Engine.flatSessions([heavy, light, heavy, heavy, heavy], kind: .weighted) == 0)
    }

    @Test func anyRepGainedResetsTheCount() {
        let flat = session(140, 9, 8, 8)
        #expect(Engine.flatSessions([session(140, 9, 9, 8), flat, flat, flat], kind: .weighted) == 0)
        #expect(Engine.flatSessions([session(140, 10, 7, 7), flat, flat, flat], kind: .weighted) == 0)
    }

    @Test func aBadDayDoesNotCountAsAGainAfterwards() {
        let good = session(140, 10, 10, 9), bad = session(140, 8, 7, 6), back = session(140, 9, 9, 9)
        #expect(Engine.flatSessions([good, back, bad, good], kind: .weighted) == 3)
    }

    @Test func deloadStaysOnTheIncrementAndAboveZero() {
        let light = session(5, 9, 9, 9)
        #expect(next(light, light, light, light).plateau?.deloadWeight == nil)
        let added = session(10, 7, 7, bodyweight: 200)
        let target = next(added, added, added, added, with: settings(.bodyweight, 6, 10), sets: 2)
        #expect(target.plateau?.deloadWeight == 0)
    }
}

struct ExerciseKindTests {
    @Test func assistedProgressIsLessAssistance() {
        let assisted = settings(.assisted, 6, 10)
        let up = next(session(60, 10, 10, 10), with: assisted)
        #expect(up.weight == 55)
        #expect(up.reason.contains("take off 5 lb"))

        let tooHard = next(session(40, 4, 4), session(40, 5, 4), with: assisted, sets: 2)
        #expect(tooHard.action == .reduce)
        #expect(tooHard.weight == 45)
    }

    @Test func assistedWorkingWeightIsTheLeastAssistance() {
        let mixed = Engine.Session(sets: [.init(weight: 60, amount: 10), .init(weight: 50, amount: 8)])
        #expect(Engine.workingWeight(mixed, kind: .assisted) == 50)
        #expect(Engine.workingWeight(mixed, kind: .weighted) == 60)
    }

    @Test func assistedNeverGoesBelowZeroThenGraduates() {
        let assisted = settings(.assisted, 6, 10, step: 10)
        #expect(next(session(5, 10, 10), with: assisted, sets: 2).weight == 0)
        let done = next(session(0, 10, 10), with: assisted, sets: 2)
        #expect(done.weight == 0)
        #expect(done.reason.contains("bodyweight version"))
    }

    @Test func assistedPlateauAddsAssistance() {
        let stuck = session(50, 8, 7, bodyweight: 200)
        let target = next(stuck, stuck, stuck, stuck, with: settings(.assisted, 6, 10), sets: 2)
        #expect(target.plateau?.deloadWeight == 65)
    }

    @Test func bodyweightAddsLoadOnlyWhenAllowed() {
        #expect(next(session(0, 10, 10), with: settings(.bodyweight, 6, 10), sets: 2).weight == 5)
        let repsOnly = next(session(0, 20, 20), with: settings(.bodyweight, 10, 20, step: 0), sets: 2)
        #expect(repsOnly.weight == 0)
        #expect(repsOnly.amounts == [21, 20])
    }

    @Test func bodyweightAloneCannotBeReduced() {
        let hard = session(0, 4, 3)
        let target = next(hard, hard, with: settings(.bodyweight, 6, 10), sets: 2)
        #expect(target.action == .addReps)
        #expect(target.weight == 0)
    }

    @Test func dumbbellsReadPerHand() {
        let target = next(session(50, 12, 12), with: settings(.dumbbell), sets: 2)
        #expect(target.weight == 55)
        #expect(target.reason.contains("50 lb per hand"))
    }

    @Test func timedExercisesProgressInSeconds() {
        let plank = settings(.timed, 30, 60, step: 0)
        #expect(next(session(0, 45, 40), with: plank, sets: 2).amounts == [45, 45])
        #expect(next(session(0, 60, 60), with: plank, sets: 2).amounts == [65, 60])
        let carry = next(session(70, 60, 60), with: settings(.timed, 30, 60, step: 5), sets: 2)
        #expect(carry.weight == 75)
        #expect(carry.amounts == [30, 30])
    }

    @Test func everyTargetExplainsItself() {
        for kind in ExerciseKind.allCases {
            for amounts in [[12, 12], [9, 8], [3, 2], [30, 60]] {
                let last = Engine.Session(sets: amounts.map { .init(weight: 50, amount: $0) })
                for history in [[], [last], [last, last], [last, last, last, last]] {
                    let target = Engine.nextTarget(history: history, settings: settings(kind), setCount: 2)
                    #expect(target.reason.count > 20)
                    #expect(target.amounts.count == 2)
                }
            }
        }
    }
}

/// The worked example in the README. If this fails, the README needs the new wording too.
struct ReadmeExampleTests {
    private let bench = settings(.weighted, 5, 8)

    @Test func moreReps() {
        let target = next(session(185, 8, 7, 6), with: bench)
        #expect(target.weight == 185)
        #expect(target.amounts == [8, 7, 7])
        #expect(target.reason == "Last time: 8, 7, 6 at 185 lb. Get one more rep on set 3. When all sets reach 8 reps, the weight goes up.")
    }

    @Test func moreWeight() {
        let target = next(session(185, 8, 8, 8), with: bench)
        #expect(target.weight == 190)
        #expect(target.amounts == [5, 5, 5])
        #expect(target.reason == "All 3 sets hit 8 reps at 185 lb, so add 5 lb and start again at 5 reps.")
    }

    @Test func doubleJump() {
        let target = next(session(185, 8, 8, 8, left: 3), with: bench)
        #expect(target.weight == 195)
        #expect(target.amounts == [5, 5, 5])
        #expect(target.reason == "All 3 sets hit 8 reps at 185 lb with 3 or more left. Your estimated 1RM of 234 lb "
            + "predicts about 6 reps at 195 lb, so take a double jump.")
    }
}
