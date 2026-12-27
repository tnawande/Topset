import Foundation
import SwiftData
import Testing
@testable import Topset

/// Four days, with Rest third. The clock is passed in: December 26, 2026 in Toronto is a Saturday.
@MainActor struct RestDayTests {
    let container: ModelContainer
    let flow: WorkoutFlow
    var context: ModelContext { container.mainContext }
    private let toronto: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }()

    init() throws {
        container = try Persistence.container(inMemory: true)
        flow = WorkoutFlow(context: container.mainContext)
        container.mainContext.insert(Exercise(key: "Bench", name: "Bench"))
        for (order, name) in ["Push", "Pull", "Rest", "Legs"].enumerated() {
            let day = WorkoutTemplate(name: name, order: order, isRest: name == "Rest")
            container.mainContext.insert(day)
            if !day.isRest { day.items = [TemplateItem(exerciseKey: "Bench", sets: 1, order: 0)] }
        }
        try container.mainContext.save()
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        toronto.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private func day(_ name: String) -> WorkoutTemplate { flow.plan.days.first { $0.name == name }! }
    private var upNext: String? { flow.plan.upNext?.name }
    private var saved: [String] { flow.plan.done.map(\.name) }
    private func today(_ now: Date) -> Plan.Today { flow.plan.today(now: now, calendar: toronto) }
    private func lastUsed() -> [Date?] { flow.plan.days.map(\.lastUsed) }

    @discardableResult
    private func rest(_ now: Date) -> Bool { flow.logRestDay(day("Rest"), now: now, calendar: toronto) }
    private func undo(_ now: Date) { flow.undoRestDay(now: now, calendar: toronto) }
    @discardableResult
    private func train(_ name: String?, _ start: Date) -> Workout {
        let workout = flow.start(name.map(day), bodyweight: nil)
        if name == nil { flow.add(context.exercise("Bench")!, to: workout, sets: 1) }
        workout.startedAt = start
        flow.edit(workout.sortedEntries[0].sortedSets[0], weight: 100, amount: 8, repsLeft: nil)
        flow.log(workout.sortedEntries[0].sortedSets[0])
        flow.finish(workout, updateTemplate: false, calendar: toronto)
        return workout
    }

    // MARK: One a day

    @Test func onlyOneRestDayFitsInADay() {
        train("Pull", at(25, 18))
        #expect(today(at(26, 9)) == .open)
        #expect(rest(at(26, 9)) && today(at(26, 9)) == .rested)
        #expect(!rest(at(26, 9, 1)) && !rest(at(26, 23, 59)))
        #expect(saved == ["Rest", "Pull"])
    }

    @Test func restIsNotLoggedOnADayYouTrained() {
        train("Pull", at(26, 10))
        #expect(upNext == "Rest" && today(at(26, 20)) == .trained)
        #expect(!rest(at(26, 20)))
        #expect(saved == ["Pull"] && upNext == "Rest")
        // The next day it's open again.
        #expect(today(at(27, 8)) == .open && rest(at(27, 8)))
    }

    @Test func eachSideOfMidnightIsItsOwnDay() {
        train("Pull", at(25, 18))
        #expect(rest(at(26, 23, 59)) && !rest(at(26, 23, 59)))
        #expect(today(at(27, 0, 1)) == .open)
        #expect(rest(at(27, 0, 1)) && !rest(at(27, 0, 2)))
        #expect(saved == ["Rest", "Rest", "Pull"])
        // Undo only takes back its own day.
        undo(at(27, 0, 3))
        #expect(today(at(27, 0, 3)) == .open && today(at(26, 23, 59)) == .rested && saved == ["Rest", "Pull"])
    }

    @Test func aWorkoutPastMidnightLeavesTheNewDayOpen() {
        train("Pull", at(26, 23, 30))
        #expect(today(at(26, 23, 59)) == .trained && today(at(27, 0, 30)) == .open)
        #expect(rest(at(27, 9)))
    }

    /// 11 PM on Saturday in Toronto is already Sunday in UTC.
    @Test func theDayIsThePhonesOwn() {
        rest(at(26, 23))
        var utc = toronto
        utc.timeZone = .gmt
        #expect(today(at(26, 8)) == .rested && today(at(27, 8)) == .open)
        #expect(flow.plan.today(now: at(27, 8), calendar: utc) == .rested)
    }

    // MARK: The plan

    @Test func plannedRestMovesThePlanOn() {
        train("Pull", at(25, 18))
        #expect(upNext == "Rest")
        rest(at(26, 9))
        #expect(upNext == "Legs" && flow.plan.lastDone(day("Rest")) == at(26, 9))
    }

    @Test func restingEarlyKeepsWhatWasUpNext() {
        #expect(upNext == "Push")
        rest(at(24, 9))
        #expect(upNext == "Push")
        train("Push", at(25, 18))
        let before = lastUsed()
        rest(at(26, 9))
        #expect(upNext == "Pull" && lastUsed() == before)
        // It still counts as the last time you rested.
        #expect(flow.plan.lastDone(day("Rest")) == at(26, 9))
        train("Pull", at(27, 18))
        #expect(upNext == "Rest")
    }

    /// Deleting an old rest day must not make the plan follow one that was taken early.
    @Test func deletingAPlannedRestIgnoresEarlyOnes() {
        rest(at(20, 9))
        train("Pull", at(21, 18))
        rest(at(22, 9))
        #expect(upNext == "Legs")
        HistoryStore(context: context).delete(flow.plan.done[0])
        #expect(upNext == "Rest" && day("Rest").lastUsed == nil && saved == ["Pull", "Rest"])
    }

    @Test func withTwoRestDaysThePlannedOneIsUsed() {
        let second = WorkoutTemplate(name: "Second rest", order: 4, isRest: true)
        context.insert(second)
        train("Pull", at(25, 18))
        #expect(flow.logRestDay(second, now: at(26, 9), calendar: toronto))
        #expect(upNext == "Legs" && saved == ["Rest", "Pull"])
    }

    // MARK: Undo

    @Test func undoPutsAPlannedRestBack() {
        rest(at(20, 9))
        train("Pull", at(21, 18))
        rest(at(22, 9))
        train("Pull", at(25, 18))
        let before = lastUsed(), history = saved
        rest(at(26, 9))
        #expect(upNext == "Legs")
        undo(at(26, 9, 1))
        #expect(upNext == "Rest" && lastUsed() == before && saved == history && today(at(26, 9, 1)) == .open)
        #expect(rest(at(26, 9, 2)) && upNext == "Legs")
    }

    @Test func undoPutsAnEarlyRestBack() {
        train("Push", at(25, 18))
        let before = lastUsed()
        rest(at(26, 9))
        undo(at(26, 9, 1))
        #expect(upNext == "Pull" && lastUsed() == before && saved == ["Push"])
        #expect(flow.plan.lastDone(day("Rest")) == nil)
    }

    /// Before this rule, a double tap saved two.
    @Test func undoClearsADayWithTwo() {
        train("Pull", at(25, 18))
        for minute in 0...1 {
            let old = Workout(name: "Rest", templateID: day("Rest").uuid)
            old.isRest = true
            (old.startedAt, old.endedAt) = (at(26, 9, minute), at(26, 9, minute))
            day("Rest").lastUsed = old.startedAt
            context.insert(old)
        }
        context.commit()
        #expect(today(at(26, 10)) == .rested)
        undo(at(26, 10))
        #expect(saved == ["Pull"] && upNext == "Rest" && day("Rest").lastUsed == nil)
    }

    // MARK: Training after all

    @Test func aWorkoutReplacesThatDaysRest() {
        train("Pull", at(24, 18))
        rest(at(25, 9))
        train("Legs", at(26, 18))
        train("Push", at(27, 10))
        train("Pull", at(27, 12))
        rest(at(28, 9))
        #expect(upNext == "Legs")
        train("Legs", at(28, 18))
        // Only the 28th's rest day is gone, and the plan follows the workout.
        #expect(saved == ["Legs", "Pull", "Push", "Legs", "Rest", "Pull"])
        #expect(upNext == "Push" && day("Rest").lastUsed == at(25, 9) && today(at(28, 20)) == .trained)
    }

    @Test func anEmptyWorkoutTakesTheRestDaysPlaceButNotItsTurn() {
        train("Pull", at(25, 18))
        rest(at(26, 9))
        train(nil, at(26, 18))
        #expect(saved == ["Workout", "Pull"] && upNext == "Rest")
    }

    @Test func aWorkoutKeepsRestDaysOnOtherDays() {
        rest(at(26, 23, 59))
        train("Push", at(27, 0, 1))
        #expect(saved == ["Push", "Rest"])
        // Started on the 28th, finished after midnight: it's the 28th's workout.
        rest(at(28, 9))
        train("Pull", at(28, 23, 30))
        #expect(saved == ["Pull", "Push", "Rest"])
    }

    @Test func discardingAWorkoutKeepsTheRestDay() {
        train("Pull", at(25, 18))
        rest(at(26, 9))
        flow.discard(flow.start(day("Legs"), bodyweight: nil))
        #expect(today(at(26, 20)) == .rested && upNext == "Legs")
    }

    // MARK: Words on screen

    @Test func theHighlightedDaySaysWhy() {
        train("Push", at(25, 18))
        let plan = flow.plan
        #expect(plan.status(of: day("Pull"), selected: day("Pull")) == "Up next")
        #expect(plan.status(of: day("Legs"), selected: day("Legs")) == "Selected")
        // The next day keeps its label when you pick another one, and the rest have none.
        #expect(plan.status(of: day("Pull"), selected: day("Legs")) == "Up next")
        #expect(plan.status(of: day("Push"), selected: day("Legs")) == nil)
    }

    @Test func daysYouNeverDidHaveNoDate() {
        train("Push", at(25, 18))
        #expect(flow.plan.lastDone(day("Push")) == at(25, 18) && flow.plan.lastDone(day("Legs")) == nil)
    }

    @Test func aRestDayIsNotCalledAWorkout() {
        #expect(train("Push", at(25, 18)).noun == "workout")
        rest(at(26, 9))
        #expect(flow.plan.done[0].noun == "rest day")
    }
}
