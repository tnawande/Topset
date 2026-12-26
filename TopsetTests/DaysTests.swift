import Foundation
import SwiftData
import Testing
@testable import Topset

/// Evening workouts are where day bugs hide: 9 PM in Toronto is already tomorrow in UTC.
@MainActor struct DaysTests {
    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_CA")
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }
    private let toronto = Self.calendar("America/Toronto")

    private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        toronto.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func nineInTheEveningInTorontoIsStillToday() {
        let workout = at(2026, 12, 25, 21)
        // The trap: this moment falls on the 26th in UTC.
        #expect(Self.calendar("UTC").component(.day, from: workout) == 26)

        #expect(Days.stamp(workout, calendar: toronto) == "2026-12-25")
        #expect(Days.long(workout, calendar: toronto).contains("25"))
        #expect(Days.full(workout, calendar: toronto).contains("25"))
        #expect(Days.ago(workout, now: at(2026, 12, 25, 23, 59), calendar: toronto) == "Today")
        // Three hours later, but past midnight.
        #expect(Days.ago(workout, now: at(2026, 12, 26, 0, 1), calendar: toronto) == "Yesterday")
        #expect(Days.ago(workout, now: at(2026, 12, 26, 23, 0), calendar: toronto) == "Yesterday")
        #expect(Days.ago(workout, now: at(2026, 12, 27, 0, 1), calendar: toronto) == "2 days ago")
    }

    /// The bug that was reported: exported at 9:40 PM on the 25th, named for the 26th.
    @Test func backupsAreNamedForTheLocalDay() {
        #expect(Days.stamp(at(2026, 12, 25, 21, 40), calendar: toronto) == "2026-12-25")
        #expect(Days.stamp(at(2026, 12, 31, 23, 59), calendar: toronto) == "2026-12-31")
        #expect(Days.stamp(at(2026, 7, 1, 20, 30), calendar: toronto) == "2026-07-01") // Summer time.
        #expect(Days.stamp(at(2026, 12, 25, 21, 40), calendar: Self.calendar("Asia/Tokyo")) == "2026-12-26")
        // The view passes no calendar, so the default has to be the phone's.
        let now = Date.now
        #expect(Days.stamp(now) == Days.stamp(now, calendar: .current))
    }

    /// Weeks start on Sunday in Canada. Saturday 9 PM in Toronto is Sunday in UTC, so UTC would move its sets to the next week.
    @Test func weeklySetsUseTheLocalWeek() throws {
        let container = try Persistence.container(inMemory: true)
        let context = container.mainContext
        func workout(_ start: Date, sets: Int) -> Workout {
            let workout = Workout(name: "Day")
            context.insert(workout)
            (workout.startedAt, workout.endedAt) = (start, start.addingTimeInterval(3_600))
            let entry = WorkoutEntry(exercise: Exercise(key: UUID().uuidString, name: "Bench"), order: 0)
            context.insert(entry)
            entry.workout = workout
            for order in 0..<sets {
                let set = SetEntry(order: order, weight: 100, amount: 8)
                context.insert(set)
                set.entry = entry
                set.isDone = true
            }
            return workout
        }
        let saturday = workout(at(2026, 12, 26, 21), sets: 5), friday = workout(at(2026, 12, 25, 21), sets: 3)
        let sunday = workout(at(2026, 12, 27, 9), sets: 2)
        let weeks = HistoryStore.weeks([sunday, saturday, friday], calendar: toronto)
        #expect(weeks.map(\.workingSets) == [2, 8])
        #expect(weeks[1].start == at(2026, 12, 20, 0))
        #expect(HistoryStore.weeks([sunday, saturday, friday], calendar: Self.calendar("UTC")).map(\.workingSets) == [7, 3])

        let now = at(2026, 12, 26, 23)
        #expect(Days.weekTitle(weeks[1].start, now: now, calendar: toronto) == "This week")
        #expect(Days.weekTitle(weeks[1].start, now: at(2026, 12, 27, 0, 1), calendar: toronto) == "Last week")
    }

    @Test func aWorkoutPastMidnightKeepsTheDayItStarted() throws {
        let container = try Persistence.container(inMemory: true)
        let flow = WorkoutFlow(context: container.mainContext)
        let exercise = Exercise(key: "Bench", name: "Bench"), day = WorkoutTemplate(name: "Push", order: 0)
        container.mainContext.insert(exercise)
        container.mainContext.insert(day)
        day.items = [TemplateItem(exerciseKey: "Bench", sets: 1, order: 0)]
        let workout = flow.start(day, bodyweight: nil)
        workout.startedAt = at(2026, 12, 25, 23, 30)
        flow.edit(workout.sortedEntries[0].sortedSets[0], weight: 100, amount: 8, repsLeft: nil)
        flow.log(workout.sortedEntries[0].sortedSets[0])
        flow.finish(workout, updateTemplate: false)
        #expect(day.lastUsed == workout.startedAt)
    }
}
