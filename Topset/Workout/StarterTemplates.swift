import Foundation
import SwiftData

/// The six starting days. Everything here is editable in the app.
enum StarterTemplates {
    static let days: [(name: String, items: [(key: String, sets: Int)])] = [
        ("Chest / Bis", [
            ("Barbell_Bench_Press_-_Medium_Grip", 3), ("Incline_Dumbbell_Press", 3), ("Cable_Crossover", 3),
            ("Side_Lateral_Raise", 3), ("Barbell_Curl", 3), ("Hammer_Curls", 3),
        ]),
        ("Back / Tris", [
            ("Pullups", 3), ("Bent_Over_Barbell_Row", 3), ("Seated_Cable_Rows", 3), ("Face_Pull", 3),
            ("Triceps_Pushdown", 3), ("Cable_Rope_Overhead_Triceps_Extension", 3),
        ]),
        ("Legs", [
            ("Barbell_Squat", 3), ("Romanian_Deadlift", 3), ("Leg_Press", 3), ("Seated_Leg_Curl", 3),
            ("Leg_Extensions", 3), ("Standing_Calf_Raises", 4),
        ]),
        ("Chest / Back", [
            ("Barbell_Incline_Bench_Press_-_Medium_Grip", 3), ("Wide-Grip_Lat_Pulldown", 3), ("Dumbbell_Bench_Press", 3),
            ("One-Arm_Dumbbell_Row", 3), ("Butterfly", 3), ("Reverse_Machine_Flyes", 3),
        ]),
        ("Arms", [
            ("Close-Grip_Barbell_Bench_Press", 3), ("EZ-Bar_Curl", 3), ("Triceps_Pushdown_-_Rope_Attachment", 3),
            ("Incline_Dumbbell_Curl", 3), ("EZ-Bar_Skullcrusher", 3), ("Side_Lateral_Raise", 3),
        ]),
        ("Rest", []),
    ]

    @MainActor
    static func seed(_ context: ModelContext) throws {
        guard try context.fetchCount(FetchDescriptor<WorkoutTemplate>()) == 0 else { return }
        for (order, day) in days.enumerated() {
            let template = WorkoutTemplate(name: day.name, order: order, isRest: day.items.isEmpty)
            context.insert(template)
            template.items = day.items.enumerated().map { TemplateItem(exerciseKey: $1.key, sets: $1.sets, order: $0) }
        }
        try context.save()
    }
}
