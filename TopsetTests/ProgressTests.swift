import Foundation
import SwiftData
import Testing
@testable import Topset

// MARK: Strength

struct StrengthTests {
    private func day(_ index: Int) -> Date { Date(timeIntervalSinceReferenceDate: Double(index) * 86_400) }
    private func session(_ index: Int, _ sets: [(Double, Int)], bodyweight: Double? = nil) -> Strength.Session {
        .init(id: UUID(), date: day(index), sets: sets.map { .init(id: UUID(), weight: $0.0, amount: $0.1) }, bodyweight: bodyweight)
    }

    @Test func theBestSetIsTheHighestEstimatedMaxNotTheHeaviest() {
        let points = Strength.summary([session(0, [(200, 3), (185, 6), (185, 5)])], kind: .weighted).points
        #expect(points[0].best.weight == 185 && points[0].best.amount == 6)
        #expect(abs(points[0].estimatedMax! - 222) < 0.001)
    }

    @Test func oneSessionIsOneDotAndNoChange() {
        let one = Strength.summary([session(0, [(110, 7)])], kind: .weighted)
        #expect(one.dots.count == 1 && one.change(at: one.dots[0].id) == nil)
        let two = Strength.summary([session(0, [(110, 7)]), session(3, [(110, 9)])], kind: .weighted)
        #expect(two.dots.count == 2 && two.change(at: two.dots[0].id) == nil)
        // 135.7 to 143 shows as 136 to 143.
        #expect(two.change(at: two.dots[1].id) == 7)
    }

    @Test func theChangeMatchesTheRoundedNumbersOnScreen() {
        // 157.3 to 155.8 shows as 157 to 156, so it has to say 1 and not 2.
        let summary = Strength.summary([session(0, [(60, 10)], bodyweight: 178), session(7, [(55, 8)], bodyweight: 178)], kind: .assisted)
        #expect(summary.change(at: summary.dots[1].id) == -1)
    }

    @Test func noSessionsIsEmpty() {
        let none = Strength.summary([session(0, []), session(1, [(100, 0)])], kind: .weighted)
        #expect(none.points.isEmpty && none.dots.isEmpty )
        #expect(Strength.standing([], kind: .weighted).isEmpty)
    }

    @Test func yourBodyIsPartOfTheLoad() {
        #expect(abs(Strength.summary([session(0, [(0, 15)], bodyweight: 150)], kind: .bodyweight).dots[0].value - 225) < 0.001)
        #expect(abs(Strength.summary([session(0, [(40, 6)], bodyweight: 140)], kind: .assisted).dots[0].value - 120) < 0.001)
    }

    @Test func withoutAMaxRepsAreChartedOnlyAtOneWeight() {
        let same = Strength.summary([session(0, [(0, 8)]), session(1, [(0, 10)])], kind: .bodyweight)
        #expect(same.measure == .reps && same.dots.map(\.value) == [8, 10])
        let mixed = Strength.summary([session(0, [(0, 8)]), session(1, [(25, 5)])], kind: .bodyweight)
        #expect(mixed.measure == nil && mixed.dots.isEmpty && mixed.points.count == 2)
        let hold = Strength.summary([session(0, [(0, 40), (0, 55)])], kind: .timed)
        #expect(hold.measure == .seconds && hold.dots[0].value == 55)
    }

    @Test func sessionsWithoutABodyweightAreLeftOffA1RMChart() {
        let some = Strength.summary([session(0, [(0, 8)]), session(1, [(0, 8)], bodyweight: 150)], kind: .bodyweight)
        #expect(some.measure == .estimatedMax && some.dots.count == 1 && some.points.count == 2)
    }

    @Test func standingRecordsKeepTheFirstDateOnATie() {
        let sessions = [session(0, [(135, 8)]), session(5, [(135, 8), (145, 3)])]
        let found = Strength.standing(sessions, kind: .weighted)
        #expect(found.map(\.kind) == [.estimatedMax, .heaviest])
        #expect(found[0].date == day(0) && found[0].set.weight == 135)
        #expect(found[1].date == day(5) && found[1].set.weight == 145)
    }

    @Test func standingRecordsFollowTheKind() {
        #expect(Strength.standing([session(0, [(60, 8), (40, 5)])], kind: .assisted).last?.set.weight == 40)
        let plank = Strength.standing([session(0, [(0, 40)]), session(1, [(0, 55)])], kind: .timed)
        #expect(plank.map(\.kind) == [.most] && plank[0].set.amount == 55)
        // Bodyweight alone isn't a heaviest set.
        #expect(Strength.standing([session(0, [(0, 12)], bodyweight: 150)], kind: .bodyweight).map(\.kind) == [.estimatedMax])
    }

    @Test(arguments: [
        (ExerciseKind.weighted, 185.0, 7, nil as Double?, "185 × (1 + 7 ÷ 30) = 228.2 lb"),
        (.weighted, 225, 1, nil, "225 × 1 rep = 225 lb"),
        (.bodyweight, 0, 12, 150, "150 × (1 + 12 ÷ 30) = 210 lb"),
        (.bodyweight, 25, 6, 150, "(150 + 25) × (1 + 6 ÷ 30) = 210 lb"),
        (.assisted, 40, 6, 140, "(140 − 40) × (1 + 6 ÷ 30) = 120 lb"),
    ]) func theSumIsShownWithYourNumbers(kind: ExerciseKind, weight: Double, reps: Int, bodyweight: Double?, expected: String) {
        let point = Strength.summary([session(0, [(weight, reps)], bodyweight: bodyweight)], kind: kind).points[0]
        #expect(Strength.working(point, kind: kind) == expected)
    }

    @Test func crowdedLabelsMakeRoomForTheLatest() {
        #expect(Strength.labelled([day(0)], gap: 0.3) == [0])
        #expect(Strength.labelled([day(0), day(10), day(20)], gap: 0.3) == [0, 1, 2])
        #expect(Strength.labelled([day(0), day(1), day(30)], gap: 0.3) == [1, 2])
        #expect(Strength.labelled([day(0), day(29), day(30)], gap: 0.3) == [0, 2])
        #expect(Strength.labelled([day(4), day(4)], gap: 0.3) == [1])
        #expect(Strength.labelled([], gap: 0.3).isEmpty)
    }
}

// MARK: Weekly sets

struct WeeklySetsTests {
    private func lift(_ key: String, _ sets: Int, _ primary: [Muscle], _ secondary: [Muscle] = []) -> WeeklySets.Lift {
        .init(key: key, name: key, primary: primary, secondary: secondary, sets: sets)
    }

    @Test func mainMusclesCountOneAndHelpersHalf() {
        let rows = WeeklySets.rows([lift("Incline", 3, [.chest], [.frontDelts, .triceps]), lift("Fly", 3, [.chest])])
        #expect(rows.map(\.muscle) == [.chest, .frontDelts, .triceps])
        #expect(rows.map(\.total) == [6, 1.5, 1.5])
        #expect(rows[0].sources.map(\.name) == ["Incline", "Fly"])
    }

    @Test func eachDeltIsCountedApart() {
        let rows = WeeklySets.rows([lift("Press", 4, [.frontDelts], [.sideDelts]), lift("Raise", 3, [.sideDelts]), lift("Face pull", 2, [.rearDelts])])
        let totals = Dictionary(uniqueKeysWithValues: rows.map { ($0.muscle, $0.total) })
        #expect(totals == [.frontDelts: 4, .sideDelts: 5, .rearDelts: 2])
    }

    @Test func theSameExerciseTwiceInAWeekIsOneSource() {
        let rows = WeeklySets.rows([lift("Bench", 3, [.chest]), lift("Bench", 4, [.chest])])
        #expect(rows[0].total == 7 && rows[0].sources.count == 1)
    }

    @Test func aMuscleListedTwiceCountsOnceAndEmptyLiftsNever() {
        #expect(WeeklySets.rows([lift("Odd", 2, [.chest, .chest], [.chest])]).map(\.total) == [2])
        #expect(WeeklySets.rows([lift("Skipped", 0, [.chest])]).isEmpty)
        #expect(WeeklySets.untrained(WeeklySets.rows([lift("Bench", 1, [.chest])])).count == Muscle.allCases.count - 1)
    }
}

// MARK: CSV

struct SetCSVTests {
    private var toronto: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }
    private func row(_ change: (inout SetCSV.Row) -> Void = { _ in }) -> SetCSV.Row {
        // 9:30 PM on December 25 in Toronto, already December 26 in UTC.
        var row = SetCSV.Row(startedAt: Date(timeIntervalSince1970: 1_798_252_200), workout: "Push", exercise: "Bench", kind: .weighted, number: 1,
                             type: .normal, weight: 1132.5, amount: 7, repsLeft: 2, bodyweight: 150, primary: [.chest],
                             secondary: [.frontDelts, .triceps], note: "")
        change(&row)
        return row
    }
    private func fields(_ row: SetCSV.Row) -> [String] {
        SetCSV.text([row], calendar: toronto).components(separatedBy: "\r\n")[1].components(separatedBy: ",")
    }

    @Test func aRowUsesLocalTimeAndPlainNumbers() {
        #expect(fields(row()) == ["2026-12-25", "21:30", "Push", "Bench", "1", "Normal", "1132.5", "total", "7", "", "2", "150", "1396.8",
                                  "Chest", "Front delts; Triceps", ""])
    }

    @Test func everyRowHasEveryColumn() {
        #expect(fields(row()).count == SetCSV.columns.count)
        #expect(SetCSV.text([]) == SetCSV.columns.joined(separator: ",") + "\r\n")
    }

    @Test func holdsGoUnderSecondsAndLighterSetsHaveNoEstimate() {
        let hold = fields(row { $0.kind = .timed; $0.weight = 0; $0.amount = 45 })
        #expect(hold[8] == "" && hold[9] == "45" && hold[12] == "")
        #expect(fields(row { $0.type = .drop })[12] == "" && fields(row { $0.type = .warmup })[12] == "")
    }

    @Test func awkwardTextStaysInOneField() {
        #expect(SetCSV.escape("plain") == "plain")
        #expect(SetCSV.escape("a, b") == "\"a, b\"")
        #expect(SetCSV.escape("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(SetCSV.escape("two\nlines") == "\"two\nlines\"" && SetCSV.escape("two\r\nlines") == "\"two\r\nlines\"")
    }

    @Test func theFileTellsExcelItIsUTF8() {
        #expect(CSVDocument(text: "é").data == Data([0xEF, 0xBB, 0xBF, 0xC3, 0xA9]))
    }
}

// MARK: From the database

@MainActor struct ProgressStoreTests {
    let container: ModelContainer
    let store: ProgressStore
    var context: ModelContext { container.mainContext }
    /// Friday, December 25, 2026, 8 PM in Toronto.
    let friday = Date(timeIntervalSince1970: 1_798_246_800)
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        // As in Canada. Weeks start on Monday anyway.
        calendar.firstWeekday = 1
        return calendar
    }

    init() throws {
        container = try Persistence.container(inMemory: true)
        store = ProgressStore(context: container.mainContext)
        let bench = Exercise(key: "Bench", name: "Bench"), odd = Exercise(key: "Odd", name: "Odd")
        bench.primary = [.chest]
        bench.secondary = [.frontDelts]
        [bench, odd].forEach(container.mainContext.insert)
        try container.mainContext.save()
    }

    @discardableResult
    private func train(exercise key: String = "Bench", week: Int = 0, _ sets: [(Double, Int, SetType)], done: Bool = true, finished: Bool = true) -> Workout {
        let workout = Workout(name: "Push")
        context.insert(workout)
        workout.startedAt = calendar.date(byAdding: .day, value: 7 * week, to: friday)!
        if finished { workout.endedAt = workout.startedAt.addingTimeInterval(3_600) }
        let entry = WorkoutEntry(exercise: context.exercise(key)!, order: 0)
        context.insert(entry)
        entry.workout = workout
        entry.finishedAt = workout.endedAt
        entry.plannedSets = sets.count
        for (index, item) in sets.enumerated() {
            let set = SetEntry(order: index, weight: item.0, amount: item.1, type: item.2)
            context.insert(set)
            set.entry = entry
            set.isDone = done
        }
        context.commit()
        return workout
    }
    private func snapshot(week: Int = 0) -> ProgressStore.Snapshot {
        store.snapshot(now: calendar.date(byAdding: .day, value: 7 * week, to: friday)!, calendar: calendar)
    }

    @Test func nothingYet() {
        #expect(snapshot().isEmpty && snapshot().weeks.isEmpty && store.lift("Bench") == nil)
        train([(100, 8, .normal)], finished: false)
        train(exercise: "Odd", [(100, 8, .normal)], done: false)
        #expect(snapshot().isEmpty)
        #expect(snapshot().weeks.allSatisfy { $0.sets == 0 && $0.rows.isEmpty })
    }

    @Test func warmupsNeverCountAndDropSetsOnlyCountAsVolume() {
        train([(200, 10, .warmup), (100, 8, .normal), (300, 10, .drop)])
        let data = snapshot()
        #expect(data.lifts[0].latest?.best.weight == 100)
        #expect(data.weeks[0].sets == 2)
        #expect(data.weeks[0].rows.map(\.total) == [2, 1])
    }

    @Test func weeksOffAreKeptAndWeeksStartOnMonday() {
        train([(100, 8, .normal)])
        train(week: 3, [(100, 9, .normal), (100, 8, .normal)])
        let weeks = snapshot(week: 4).weeks
        #expect(weeks.map(\.sets) == [1, 0, 0, 2, 0])
        #expect(weeks.allSatisfy { calendar.component(.weekday, from: $0.start) == 2 })
    }

    @Test func recordsAreListedNewestFirstAndMatchHistory() {
        train([(100, 8, .normal)])
        #expect(snapshot().records.isEmpty)
        train(week: 1, [(100, 10, .normal)])
        let latest = train(week: 2, [(110, 8, .normal)])
        let data = snapshot(week: 2)
        #expect(data.records.map(\.text) == ["110 × 8, heaviest and best est. 1RM", "100 × 10, best est. 1RM"])
        #expect(Set(HistoryStore(context: context).records(in: latest).keys) == [data.records[0].id])
        #expect(store.lift("Bench") == data.lifts[0])
    }

    @Test func aRecordOutsideTheBestSetStillMarksItsSession() {
        train([(100, 8, .normal)])
        let second = train(week: 1, [(100, 10, .normal), (110, 3, .normal)])
        let lift = store.lift("Bench")
        // 100 × 10 is the best set, 110 × 3 the heaviest.
        #expect(lift?.latest?.best.amount == 10)
        #expect(lift?.sessionRecords == [second.entries[0].uuid: [.estimatedMax, .heaviest]])
    }

    @Test func aPlateauIsFlaggedAsOnTheWorkoutCard() {
        for week in 0..<4 { train(week: week, [(135, 9, .normal), (135, 8, .normal)]) }
        #expect(snapshot(week: 3).lifts[0].plateau?.flatSessions == 3)
        #expect(WorkoutFlow(context: context).target(for: context.exercise("Bench")!, sets: 2, bodyweight: nil).plateau?.flatSessions == 3)
        train(week: 4, [(135, 10, .normal), (135, 8, .normal)])
        #expect(snapshot(week: 4).lifts[0].plateau == nil)
    }

    @Test func editingAndDeletingChangeTheNumbers() {
        train([(100, 8, .normal)])
        let second = train(week: 1, [(200, 8, .normal)])
        let set = second.entries[0].sets[0]
        HistoryStore(context: context).edit(set, weight: 105, amount: 8, repsLeft: nil, type: .normal)
        #expect(store.lift("Bench")?.latest?.best.weight == 105)
        HistoryStore(context: context).delete(second)
        #expect(store.lift("Bench")?.summary.points.count == 1 && snapshot(week: 1).records.isEmpty)
    }

    @Test func exercisesWithoutAMuscleAreNamed() {
        train(exercise: "Odd", [(100, 8, .normal)])
        #expect(snapshot().weeks[0].unassigned == ["Odd"] && snapshot().weeks[0].rows.isEmpty)
    }

    @Test func theCSVHasOneRowPerFinishedSet() {
        train([(45, 10, .warmup), (100, 8, .normal), (80, 6, .drop)])
        train(week: 1, [(100, 8, .normal)], done: false)
        let lines = store.csv(calendar: calendar).components(separatedBy: "\r\n").dropFirst().filter { !$0.isEmpty }
        #expect(lines.count == 3)
        #expect(lines.first?.hasPrefix("2026-12-25,20:00,Push,Bench,1,Warm-up,45,total,10,") == true)
    }

    /// Two years of training should still open without a wait.
    @Test func aLongHistoryStaysQuick() {
        for week in 0..<100 { train(week: week, (0..<4).map { (Double(100 + week), 6 + $0, .normal) }) }
        let clock = ContinuousClock()
        let time = clock.measure { #expect(snapshot(week: 100).lifts[0].summary.points.count == 100) }
        #expect(time < .seconds(1))
    }
}
