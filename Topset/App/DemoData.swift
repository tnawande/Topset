#if DEBUG
import Foundation
import SwiftData

/// Made-up history for screenshots and manual testing. Launch with `-demo`, and `-sessions 2` for fewer than five (0 for none).
/// It lives in memory only and is not compiled into release builds.
@MainActor
enum DemoData {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    static func fill(_ context: ModelContext) {
        /// Exercise key, then one (weight, reps) list per past session, oldest first.
        let history: [(key: String, sessions: [(Double, [Int])], left: Int?)] = [
            ("Barbell_Bench_Press_-_Medium_Grip", [(180, [8, 8, 8]), (185, [6, 6, 5]), (185, [6, 6, 5]), (185, [6, 5, 5]), (185, [6, 6, 5])], nil),
            ("Incline_Dumbbell_Press", [(65, [10, 9, 9]), (65, [11, 10, 10]), (65, [12, 11, 11]), (65, [12, 12, 11]), (65, [12, 12, 12])], nil),
            ("Topset_Assisted_Pull-Up_Machine", [(60, [8, 8, 7]), (60, [9, 9, 8]), (60, [10, 9, 9]), (60, [10, 10, 10]), (55, [8, 7, 7])], nil),
            ("Pullups", [(10, [7, 6, 6]), (10, [8, 7, 6]), (10, [9, 8, 7]), (10, [9, 9, 8]), (10, [10, 10, 10])], nil),
            ("Leg_Press", [(360, [10, 10, 9]), (360, [11, 11, 10]), (360, [12, 12, 12]), (370, [11, 11, 10]), (370, [12, 12, 12])], 3),
            ("Plank", [(0, [40, 35]), (0, [45, 40]), (0, [45, 45]), (0, [50, 45]), (0, [55, 50])], nil),
        ]
        context.exercise(history[0].key)?.notes = "Bench pins at 6. Pinkies on the rings, elbows tucked."
        let count = UserDefaults.standard.string(forKey: "sessions").flatMap(Int.init) ?? 5
        for week in max(0, 5 - count)..<5 {
            let day = Workout(name: "Full Body")
            day.bodyweight = 178
            context.insert(day)
            let date = Calendar.current.date(byAdding: .day, value: -7 * (5 - week), to: .now)!
            day.startedAt = Calendar.current.date(bySettingHour: 18, minute: 10, second: 0, of: date)!
            day.endedAt = day.startedAt.addingTimeInterval(3900)
            for (order, lift) in history.enumerated() {
                guard let exercise = context.exercise(lift.key) else { continue }
                let entry = WorkoutEntry(exercise: exercise, order: order)
                context.insert(entry)
                entry.workout = day
                entry.finishedAt = day.endedAt
                let (weight, reps) = lift.sessions[week]
                entry.plannedSets = reps.count
                for (index, amount) in reps.enumerated() {
                    let set = SetEntry(order: index, weight: weight, amount: amount)
                    context.insert(set)
                    set.entry = entry
                    set.isDone = true
                    set.completedAt = day.startedAt.addingTimeInterval(Double(order * 600 + index * 180))
                    set.repsLeft = lift.left
                }
            }
        }
        if let first = try? context.fetch(FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.order)])).first {
            first.name = "Full Body"
            first.items.forEach(context.delete)
            first.items = history.enumerated().map { TemplateItem(exerciseKey: $1.key, sets: $1.sessions[0].1.count, order: $0) }
        }
        context.commit()
    }
}
#endif
