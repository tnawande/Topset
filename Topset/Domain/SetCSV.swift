import Foundation

/// Every set as a spreadsheet: one row per finished set, oldest first.
enum SetCSV {
    struct Row: Equatable, Sendable {
        var startedAt: Date
        var workout: String
        var exercise: String
        var kind: ExerciseKind
        /// Its place in the exercise that day, from 1.
        var number: Int
        var type: SetType
        var weight: Double
        var amount: Int
        var repsLeft: Int?
        var bodyweight: Double?
        var primary: [Muscle]
        var secondary: [Muscle]
        var note: String
    }

    static let columns = ["date", "start_time", "workout", "exercise", "set", "set_type", "weight_lb", "weight_means", "reps", "seconds",
                          "reps_left", "bodyweight_lb", "est_1rm_lb", "main_muscles", "helping_muscles", "note"]

    static func text(_ rows: [Row], calendar: Calendar = .current) -> String {
        let lines = rows.map { row -> [String] in
            let time = calendar.dateComponents([.hour, .minute], from: row.startedAt)
            let isTimed = row.kind == .timed
            // Warm-ups and drop sets have no estimate, the same as everywhere in the app.
            let max = row.type.countsTowardTarget
                ? OverloadEngine.oneRepMax(.init(weight: row.weight, amount: row.amount), kind: row.kind, bodyweight: row.bodyweight) : nil
            return [Days.stamp(row.startedAt, calendar: calendar),
                    String(format: "%02d:%02d", time.hour ?? 0, time.minute ?? 0),
                    row.workout, row.exercise, "\(row.number)", row.type.label,
                    number(row.weight), meaning(row.kind),
                    isTimed ? "" : "\(row.amount)", isTimed ? "\(row.amount)" : "",
                    row.repsLeft.map(String.init) ?? "", row.bodyweight.map(number) ?? "", max.map { number(($0 * 10).rounded() / 10) } ?? "",
                    row.primary.map(\.label).joined(separator: "; "), row.secondary.map(\.label).joined(separator: "; "), row.note]
        }
        return ([columns] + lines).map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    private static func meaning(_ kind: ExerciseKind) -> String {
        switch kind {
        case .weighted: "total"
        case .dumbbell: "per hand"
        case .bodyweight, .timed: "added"
        case .assisted: "assistance"
        }
    }

    /// Always a dot and no thousands separator, whatever the phone's region.
    private static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String((value * 100).rounded() / 100)
    }

    /// Quotes a field only when it needs it, as spreadsheets expect.
    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
