#if DEBUG
import Foundation
import SwiftData

/// Ten weeks of made-up training for screenshots, videos and manual testing. The sets are the same on every launch,
/// and the dates count back from today. It lives in memory only and is not compiled into release builds.
///
/// Launch with `-demo`. Add `-sessions 5` for only the last five workouts (0 for none), or `-underway` to open with
/// today's workout already done and ready to finish. To open it from the Home Screen icon in the simulator:
///
///     xcrun simctl spawn booted defaults write com.tnawande.Topset demo -bool YES
@MainActor
enum DemoData {
    static let bodyweight = 178.0
    static let mainLift = "Smith_Machine_Incline_Bench_Press"

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-demo") || UserDefaults.standard.bool(forKey: "demo")
    }

    /// Fills the store the way the launch arguments ask.
    static func fill(_ context: ModelContext) {
        // For this launch only, so a bodyweight saved in the simulator never shows up in a demo.
        var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments["bodyweight"] = bodyweight
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)

        fill(context, sessions: UserDefaults.standard.string(forKey: "sessions").flatMap(Int.init))
        if ProcessInfo.processInfo.arguments.contains("-underway") { startToday(context) }
    }

    // MARK: The training

    private struct Day {
        var name: String
        /// Rounds of the split this day was skipped in.
        var skipped: [Int] = []
        /// Exercise key, then one "weight reps reps reps" per session, oldest first.
        var lifts: [(key: String, log: String)] = []
    }

    /// One round of the split, in training order. There are eleven rounds. The sixth follows a few days away, so most lifts dip.
    private static let days = [
        Day(name: "Chest / Back / Side Delt", lifts: [
            (mainLift, "120 10 9 9, 120 10 10 10, 125 9 9 9, 125 10 9 9, 125 10 10 10, 130 8 8 7, 130 9 8 8, 130 9 9 9, 130 10 9 9, 130 10 10 10, 135 8 8 8"),
            ("Wide-Grip_Lat_Pulldown", "130 10 9 9, 130 10 10 9, 130 11 10 10, 130 12 11 10, 130 12 12 12, 135 8 8 8, 135 10 9 8, 135 10 10 9, 135 11 10 10, 135 11 11 10, 135 12 11 10"),
            ("Butterfly", "130 12 11 10, 130 12 12 11, 130 13 12 12, 130 14 13 12, 130 14 14 13, 130 13 12 11, 130 15 14 13, 130 15 15 15, 135 12 11 10, 135 12 12 11, 135 13 12 12"),
            ("One-Arm_Dumbbell_Row", "65 10 10 9, 65 11 10 10, 65 12 11 11, 65 12 12 12, 70 9 9 8, 70 8 8 8, 70 10 9 9, 70 10 10 10, 70 11 10 10, 70 11 11 10, 70 12 11 11"),
            ("Side_Lateral_Raise", "15 14 13 12, 15 15 14 13, 15 15 15 15, 20 10 10 9, 20 11 10 10, 20 10 10 9, 20 11 11 10, 20 12 11 11, 20 12 12 12, 20 13 12 12, 20 13 13 12"),
        ]),
        Day(name: "Arms", skipped: [5], lifts: [
            ("Close-Grip_Barbell_Bench_Press", "135 8 7 7, 135 8 8 8, 140 6 6 6, 140 7 7 6, 140 8 7 7, 140 8 8 8, 145 6 6 5, 145 7 6 6, 145 7 7 6, 145 7 7 7"),
            ("EZ-Bar_Curl", "55 10 9 9, 55 11 10 9, 55 11 11 10, 55 12 11 11, 55 12 12 12, 60 8 8 8, 60 9 9 8, 60 10 9 9, 60 10 10 9, 60 11 10 10"),
            ("Triceps_Pushdown_-_Rope_Attachment", "45 13 12 12, 45 14 13 12, 45 14 14 13, 45 15 14 14, 45 15 15 15, 50 11 10 10, 50 12 11 11, 50 12 12 11, 50 13 12 12, 50 13 13 12"),
            ("Incline_Dumbbell_Curl", "20 12 11 10, 20 12 12 11, 20 13 12 11, 20 13 13 12, 20 14 13 13, 20 13 13 12, 20 14 14 13, 20 15 14 13, 20 15 15 14, 20 15 15 15"),
        ]),
        Day(name: "Legs", skipped: [2], lifts: [
            ("Barbell_Squat", "205 7 7 6, 205 8 7 7, 205 8 8 8, 215 7 6 6, 215 6 5 5, 215 7 7 7, 215 8 7 7, 215 8 8 8, 225 5 5 5, 225 6 6 5"),
            ("Romanian_Deadlift", "185 8 7 7, 185 8 8 8, 195 6 6 6, 195 7 7 6, 195 7 6 6, 195 8 7 7, 195 8 8 7, 195 8 8 8, 205 6 6 5, 205 7 6 6"),
            ("Leg_Press", "320 10 10 9, 320 11 10 10, 320 12 12 12, 330 9 9 8, 330 9 8 8, 330 10 10 9, 330 11 11 10, 330 12 12 12, 340 9 9 8, 340 10 9 9"),
            ("Seated_Leg_Curl", "90 12 11 10, 90 12 12 11, 90 13 12 12, 90 14 13 13, 90 13 13 12, 90 15 14 13, 90 15 15 15, 95 11 11 10, 95 12 11 11, 95 12 12 11"),
            ("Standing_Calf_Raises", "140 12 11 11 10, 140 12 12 11 11, 140 13 12 12 11, 140 13 13 12 12, 140 12 12 11 11, 140 14 13 13 12, 140 15 14 13 13, 140 15 15 15 15, 145 12 12 11 11, 145 13 12 12 11"),
        ]),
        Day(name: "Chest / Bis", lifts: [
            // The plateau: nothing gained in the last three sessions.
            ("Barbell_Bench_Press_-_Medium_Grip", "175 7 6 6, 175 7 7 7, 175 8 8 8, 180 6 6 6, 180 7 7 6, 180 7 6 6, 180 8 8 8, 185 6 6 5, 185 6 5 5, 185 6 6 5, 185 6 5 5"),
            ("Cable_Crossover", "30 12 11 11, 30 13 12 12, 30 14 13 12, 30 15 14 13, 30 15 15 15, 35 10 10 9, 35 11 10 10, 35 12 11 10, 35 12 12 11, 35 13 12 12, 35 13 13 12"),
            ("Barbell_Curl", "65 9 8 8, 65 10 9 8, 65 10 10 9, 65 11 10 10, 65 11 11 10, 65 10 10 9, 65 12 11 10, 65 12 12 11, 65 12 12 12, 70 8 8 8, 70 9 8 8"),
            ("Hammer_Curls", "25 12 11 11, 25 12 12 11, 25 13 12 12, 25 14 13 12, 25 14 14 13, 25 13 13 12, 25 15 14 14, 25 15 15 15, 30 10 10 9, 30 11 10 10, 30 11 11 10"),
        ]),
        Day(name: "Back / Tris", lifts: [
            ("Pullups", "5 8 7 6, 5 8 8 7, 5 9 8 8, 5 10 9 8, 5 10 10 10, 10 7 7 6, 10 8 7 7, 10 8 8 8, 10 9 8 8, 10 9 9 8, 10 10 9 9"),
            ("Bent_Over_Barbell_Row", "135 7 7 6, 135 8 7 7, 135 8 8 8, 140 6 6 6, 140 7 7 6, 140 6 6 6, 140 7 7 7, 140 8 8 7, 140 8 8 8, 145 6 6 5, 145 7 6 6"),
            ("Face_Pull", "50 10 10 9, 50 11 10 10, 50 12 11 11, 50 12 12 12, 55 9 8 8, 55 9 9 8, 55 10 10 9, 55 11 10 10, 55 11 11 11, 55 12 11 11, 55 12 12 12"),
            ("Triceps_Pushdown", "50 12 12 11, 50 13 12 12, 50 14 13 12, 50 15 14 13, 50 15 15 15, 55 11 10 10, 55 12 11 10, 55 12 12 12, 55 13 12 12, 55 13 13 12, 55 14 13 13"),
            ("Cable_Rope_Overhead_Triceps_Extension", "40 12 11 10, 40 12 12 11, 40 13 12 12, 40 13 13 12, 40 14 13 13, 40 13 12 12, 40 14 14 13, 40 15 14 14, 40 15 15 15, 45 11 10 10, 45 11 11 10"),
        ]),
        Day(name: "Rest"),
    ]

    /// Today comes right after the last rest day, so "Chest / Back / Side Delt" is up next. Life added five extra days off.
    private static func daysAgo(round: Int, day: Int) -> Int {
        let extra = round < 3 ? 5 : round < 5 ? 4 : round < 9 ? 1 : 0
        return 6 * (11 - round) - day + extra
    }

    // MARK: Filling the store

    static func fill(_ context: ModelContext, sessions limit: Int? = nil, now: Date = .now, calendar: Calendar = .current) {
        if let lift = context.exercise(mainLift) {
            (lift.low, lift.high) = (8, 10)
            lift.isFavourite = true
            lift.notes = "Bench on the third notch. Stop an inch above the chest."
        }
        let templates = makeTemplates(context)

        var sessions = (0..<11).flatMap { round in days.indices.map { (round: round, day: $0) } }
            .filter { !days[$0.day].skipped.contains($0.round) }
        if let limit { sessions = sessions.suffix(max(0, limit)) }
        for (round, index) in sessions {
            let day = days[index]
            let date = calendar.date(byAdding: .day, value: -daysAgo(round: round, day: index), to: now)!
            let start = calendar.date(bySettingHour: 17, minute: 20 + (round * 7 + index * 11) % 35, second: 0, of: date)!
            let workout = Workout(name: day.name, templateID: templates[index].uuid)
            context.insert(workout)
            workout.startedAt = start
            workout.bodyweight = bodyweight
            workout.isRest = day.lifts.isEmpty
            workout.endedAt = workout.isRest ? start : start.addingTimeInterval(Double(day.lifts.count * 12 + (round * 5 + index) % 9) * 60)
            templates[index].lastUsed = start
            let session = round - day.skipped.count { $0 < round }
            for (order, lift) in day.lifts.enumerated() {
                add(lift.key, log: lift.log, session: session, order: order, to: workout, context)
            }
        }
        context.commit()
    }

    /// The split in the order of the Today screen.
    private static func makeTemplates(_ context: ModelContext) -> [WorkoutTemplate] {
        (try? context.fetch(FetchDescriptor<WorkoutTemplate>()))?.forEach(context.delete)
        let shown = ["Chest / Bis", "Back / Tris", "Rest", "Chest / Back / Side Delt", "Arms", "Legs"]
        return days.map { day in
            let template = WorkoutTemplate(name: day.name, order: shown.firstIndex(of: day.name)!, isRest: day.lifts.isEmpty)
            context.insert(template)
            template.items = day.lifts.enumerated().map { TemplateItem(exerciseKey: $1.key, sets: reps($1.log, session: 0).count, order: $0) }
            return template
        }
    }

    private static func numbers(_ log: String, session: Int) -> [Double] {
        log.components(separatedBy: ", ")[session].split(separator: " ").compactMap { Double($0) }
    }
    private static func reps(_ log: String, session: Int) -> [Int] { numbers(log, session: session).dropFirst().map { Int($0) } }

    private static func add(_ key: String, log: String, session: Int, order: Int, to workout: Workout, _ context: ModelContext) {
        guard let exercise = context.exercise(key), let end = workout.endedAt else { return }
        let entry = WorkoutEntry(exercise: exercise, order: order)
        context.insert(entry)
        entry.workout = workout
        entry.finishedAt = end
        let weight = numbers(log, session: session)[0], reps = reps(log, session: session)
        entry.plannedSets = reps.count
        for (index, amount) in reps.enumerated() {
            let set = SetEntry(order: index, weight: weight, amount: amount)
            context.insert(set)
            set.entry = entry
            set.isDone = true
            set.completedAt = workout.startedAt.addingTimeInterval(Double(180 + order * 720 + index * 200))
            // Effort is optional, so only the main lift has it. Two or more left last time means a rep on every set today.
            if key == mainLift { set.repsLeft = session == 10 ? [3, 2, 2][index] : [2, 1, 1][index] }
        }
    }

    /// Today's workout an hour in, with every target hit, ready to finish.
    private static func startToday(_ context: ModelContext) {
        let templates = (try? context.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []
        guard let today = templates.first(where: { $0.name == days[0].name }) else { return }
        let workout = WorkoutFlow(context: context).start(today, bodyweight: bodyweight)
        workout.startedAt = Date.now.addingTimeInterval(-62 * 60)
        for (order, entry) in workout.sortedEntries.enumerated() {
            for (index, set) in entry.sortedSets.enumerated() {
                set.isDone = true
                set.completedAt = workout.startedAt.addingTimeInterval(Double(180 + order * 720 + index * 200))
            }
        }
        context.commit()
    }
}
#endif
