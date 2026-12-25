import Foundation

enum Format {
    /// 135, 132.5, 1,250: no trailing zeros.
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// Weight in words, for sentences: "135 lb", "50 lb per hand", "bodyweight + 25 lb".
    static func weight(_ value: Double, kind: ExerciseKind) -> String {
        switch kind {
        case .weighted: "\(number(value)) lb"
        case .dumbbell: "\(number(value)) lb per hand"
        case .bodyweight: value == 0 ? "bodyweight" : "bodyweight + \(number(value)) lb"
        case .assisted: value == 0 ? "no assistance" : "\(number(value)) lb assistance"
        case .timed: value == 0 ? "no added weight" : "\(number(value)) lb"
        }
    }

    /// Short weight for rows and buttons: "135", "BW", "BW+25", "−40".
    static func shortWeight(_ value: Double, kind: ExerciseKind) -> String {
        switch kind {
        case .weighted, .dumbbell: number(value)
        case .bodyweight: value == 0 ? "BW" : "BW+\(number(value))"
        case .assisted: value == 0 ? "BW" : "−\(number(value))"
        case .timed: value == 0 ? "–" : number(value)
        }
    }

    /// 90 → "1:30"
    static func clock(_ seconds: Int) -> String { "\(seconds / 60):" + String(format: "%02d", seconds % 60) }

    static func amount(_ value: Int, kind: ExerciseKind) -> String {
        kind == .timed ? "\(value)s" : "\(value)"
    }

    /// "135 × 8", "BW+25 × 6", or just "55s" for an unweighted hold.
    static func set(weight: Double, amount: Int, kind: ExerciseKind) -> String {
        let amount = Self.amount(amount, kind: kind)
        return kind == .timed && weight == 0 ? amount : "\(shortWeight(weight, kind: kind)) × \(amount)"
    }
}
