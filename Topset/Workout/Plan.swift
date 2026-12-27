import Foundation

/// Your days in order: what's up next, when you last did each one, and whether today can still be a rest day.
@MainActor
struct Plan {
    enum Today { case open, rested, trained }

    /// In the order of the Today screen.
    let days: [WorkoutTemplate]
    /// Finished workouts and rest days, newest first.
    let done: [Workout]

    /// The day after the one you did last, wrapping round.
    var upNext: WorkoutTemplate? {
        guard let last = days.filter({ $0.lastUsed != nil }).max(by: { $0.lastUsed! < $1.lastUsed! }),
              let index = days.firstIndex(where: { $0 === last }) else { return days.first }
        return days[(index + 1) % days.count]
    }

    /// A rest day taken early isn't tied to a day in the plan, but it still counts as the last time you rested.
    func lastDone(_ day: WorkoutTemplate) -> Date? {
        done.first { $0.templateID == day.uuid || (day.isRest && $0.isRest && $0.templateID == nil) }?.startedAt
    }

    /// Goes by the day a workout started, like the rest of the app, so one that ran past midnight leaves the new day open.
    func today(now: Date = .now, calendar: Calendar = .current) -> Today {
        let today = done.filter { calendar.isDate($0.startedAt, inSameDayAs: now) }
        return today.contains { !$0.isRest } ? .trained : today.isEmpty ? .open : .rested
    }

    /// What it says under a day's name.
    func status(of day: WorkoutTemplate, selected: WorkoutTemplate?) -> String? {
        day === upNext ? "Up next" : day === selected ? "Selected" : nil
    }
}
