import Foundation

/// Decides what to lift next. Pure functions: no database, no UI, no clock.
///
/// The method is double progression:
///  1. Keep the weight and add reps until every set reaches the top of the range.
///  2. Then add weight, go back to the bottom of the range, and repeat.
///
/// Logged effort (reps left in the tank) fine-tunes that. Without it, plain double progression applies.
enum OverloadEngine {

    // MARK: Inputs

    struct SetResult: Equatable, Sendable {
        /// Weight as logged: total, per hand, added, or assistance, depending on the exercise kind.
        var weight: Double
        /// Reps, or seconds for timed exercises.
        var amount: Int
        /// Reps left in the tank. Nil when not logged.
        var repsLeft: Int?
    }

    /// One finished session of one exercise. Warm-ups must already be removed.
    struct Session: Equatable, Sendable {
        var sets: [SetResult]
        /// How many working sets were planned that day. Zero if unknown.
        var plannedSets = 0
        /// Needed for estimated 1RM on bodyweight and assisted lifts.
        var bodyweight: Double?
    }

    struct Settings: Equatable, Sendable {
        var kind: ExerciseKind
        var low: Int
        var high: Int
        /// Smallest weight jump. Zero means progress by reps or seconds only.
        var increment: Double
    }

    // MARK: Output

    enum Action: String, Sendable { case start, addReps, repeatWeight, increase, doubleIncrease, reduce }

    struct Plateau: Equatable, Sendable {
        var flatSessions: Int
        /// About 10% lighter. Nil when there is no weight to remove.
        var deloadWeight: Double?
        var newLow: Int?
        var newHigh: Int?
    }

    struct Target: Equatable, Sendable {
        var action: Action
        /// Nil until there is some history to go on.
        var weight: Double?
        /// Reps or seconds for each working set.
        var amounts: [Int]
        /// Always filled in: why this is the target.
        var reason: String
        var plateau: Plateau?
    }

    static let flatSessionLimit = 3

    // MARK: Estimated 1RM

    /// Epley: weight × (1 + reps ÷ 30). A single is already a 1RM.
    static func epley(load: Double, reps: Int) -> Double? {
        guard load > 0, reps > 0 else { return nil }
        return reps == 1 ? load : load * (1 + Double(reps) / 30)
    }

    /// Epley turned around: how many reps should be possible at `load`.
    static func predictedReps(oneRepMax: Double, load: Double) -> Int {
        guard load > 0 else { return 0 }
        return max(0, Int((30 * (oneRepMax / load - 1) + 1e-9).rounded(.down)))
    }

    /// The load your muscles actually move. Nil when bodyweight is needed but unknown.
    static func load(weight: Double, kind: ExerciseKind, bodyweight: Double?) -> Double? {
        switch kind {
        case .weighted, .dumbbell: weight
        case .bodyweight: bodyweight.map { $0 + weight }
        case .assisted: bodyweight.map { max(0, $0 - weight) }
        case .timed: nil
        }
    }

    static func oneRepMax(_ set: SetResult, kind: ExerciseKind, bodyweight: Double?) -> Double? {
        load(weight: set.weight, kind: kind, bodyweight: bodyweight).flatMap { epley(load: $0, reps: set.amount) }
    }

    // MARK: Next target

    /// - Parameters:
    ///   - history: finished sessions, newest first.
    ///   - setCount: working sets planned for the next session.
    static func nextTarget(history: [Session], settings: Settings, setCount: Int, bodyweight: Double? = nil) -> Target {
        let sessions = history.filter { !$0.sets.isEmpty }
        let count = max(1, setCount)
        guard let last = sessions.first else {
            let unit = settings.kind == .timed ? "seconds" : "reps"
            let reason = settings.kind == .bodyweight || settings.kind == .timed
                ? "First time here. Aim for \(settings.low) \(unit) with good form."
                : settings.kind == .assisted
                ? "First time here. Set the assistance so you can do \(settings.low) reps with about 2 left."
                : "First time here. Pick a weight you can do for \(settings.low) \(unit) with about 2 left."
            return Target(action: .start, weight: settings.kind.allowsZeroWeight && settings.kind != .assisted ? 0 : nil,
                          amounts: Array(repeating: settings.low, count: count), reason: reason)
        }

        let weight = workingWeight(last, kind: settings.kind)
        var target = hitTop(last, settings)
            ? afterTopping(last, previous: sessions.dropFirst().first, weight: weight, settings: settings,
                           count: count, bodyweight: bodyweight)
            : missedTwice(sessions, weight: weight, settings: settings)
                ? reduced(last, weight: weight, settings: settings, count: count, bodyweight: bodyweight)
                : nil
        target = target ?? moreReps(last, weight: weight, settings: settings, count: count)

        // A weight change is already the answer to a plateau, so only flag one when the weight stays put.
        if target!.action == .addReps {
            target!.plateau = plateau(sessions, settings: settings, bodyweight: bodyweight)
        }
        return target!
    }

    // MARK: Rules

    /// The hardest weight used: the heaviest, or the least assistance.
    static func workingWeight(_ session: Session, kind: ExerciseKind) -> Double {
        let weights = session.sets.map(\.weight)
        return (kind == .assisted ? weights.min() : weights.max()) ?? 0
    }

    /// Every planned set was done at the working weight and reached the top of the range.
    private static func hitTop(_ session: Session, _ settings: Settings) -> Bool {
        let weight = workingWeight(session, kind: settings.kind)
        return session.sets.count >= session.plannedSets
            && session.sets.allSatisfy { $0.weight == weight && $0.amount >= settings.high }
    }

    /// True when effort was logged on every set and every set passes the test.
    private static func effort(_ session: Session, _ test: (Int) -> Bool) -> Bool {
        session.sets.allSatisfy { $0.repsLeft.map(test) ?? false }
    }

    private static func afterTopping(_ last: Session, previous: Session?, weight: Double, settings: Settings,
                                     count: Int, bodyweight: Double?) -> Target? {
        let kind = settings.kind, step = settings.increment
        let done = "\(setsText(last.sets.count)) hit \(amountText(settings.high, kind)) at \(Format.weight(weight, kind: kind))"
        guard step > 0 else { return nil }
        if kind == .assisted && weight <= 0 {
            var target = moreReps(last, weight: weight, settings: settings, count: count, uncapped: true)
            target.reason = "\(done). You no longer need the machine: switch to the bodyweight version."
            return target
        }

        // Grinding every set to failure: own the weight once more. Only ever holds you back one session.
        let alreadyRepeated = previous.map {
            workingWeight($0, kind: kind) == weight && hitTop($0, settings)
        } ?? false
        if effort(last, { $0 == 0 }) && !alreadyRepeated {
            return Target(action: .repeatWeight, weight: weight, amounts: Array(repeating: settings.high, count: count),
                          reason: "\(done), but every set went to failure. Repeat it once, then the weight goes up.")
        }

        let single = harder(weight, by: 1, settings)
        let bottom = Array(repeating: settings.low, count: count)
        let restart = "start again at \(amountText(settings.low, kind))"
        let change = kind == .assisted ? "take off" : "add"

        if effort(last, { $0 >= 3 }) {
            let double = harder(weight, by: 2, settings)
            // The weakest set gives the most cautious estimate.
            let weakest = last.sets.min { $0.amount < $1.amount }!
            let isFullDouble = abs(double - weight) == 2 * step
            if isFullDouble, let max = oneRepMax(weakest, kind: kind, bodyweight: last.bodyweight),
               let load = load(weight: double, kind: kind, bodyweight: bodyweight ?? last.bodyweight), load > 0 {
                let reps = predictedReps(oneRepMax: max, load: load)
                if reps >= settings.low {
                    return Target(action: .doubleIncrease, weight: double, amounts: bottom,
                                  reason: "\(done) with 3 or more left. Your estimated 1RM of \(Format.number(max.rounded())) lb "
                                    + "predicts about \(reps) reps at \(Format.weight(double, kind: kind)), so take a double jump.")
                }
                return Target(action: .increase, weight: single, amounts: bottom,
                              reason: "\(done) with 3 or more left, but a double jump would drop you to about \(reps) reps. "
                                + "So \(change) \(Format.number(abs(single - weight))) lb and \(restart).")
            }
        }
        return Target(action: .increase, weight: single, amounts: bottom,
                      reason: "\(done), so \(change) \(Format.number(abs(single - weight))) lb and \(restart).")
    }

    /// Even the best set fell short of the range, two sessions running at the same weight.
    private static func missedTwice(_ sessions: [Session], weight: Double, settings: Settings) -> Bool {
        guard sessions.count >= 2, settings.increment > 0 else { return false }
        return sessions.prefix(2).allSatisfy { session in
            workingWeight(session, kind: settings.kind) == weight && best(session, at: weight) < settings.low
        }
    }

    private static func reduced(_ last: Session, weight: Double, settings: Settings, count: Int, bodyweight: Double?) -> Target? {
        let kind = settings.kind
        guard var lighter = easier(weight, by: 1, settings) else { return nil }
        // If one step is not enough to get back in range, keep going, up to about 20%.
        let bestSet = SetResult(weight: weight, amount: best(last, at: weight))
        if let max = oneRepMax(bestSet, kind: kind, bodyweight: last.bodyweight) {
            var steps = 1
            while let candidate = easier(weight, by: steps, settings),
                  abs(candidate - weight) <= Swift.max(settings.increment, weight * 0.2),
                  let load = load(weight: candidate, kind: kind, bodyweight: bodyweight ?? last.bodyweight) {
                lighter = candidate
                if predictedReps(oneRepMax: max, load: load) >= settings.low { break }
                steps += 1
            }
        }
        let change = kind == .assisted ? "Go up to" : "Drop to"
        return Target(action: .reduce, weight: lighter, amounts: Array(repeating: settings.low, count: count),
                      reason: "Two sessions in a row fell short of \(amountText(settings.low, kind)) at "
                        + "\(Format.weight(weight, kind: kind)). \(change) \(Format.weight(lighter, kind: kind)) and rebuild.")
    }

    private static func moreReps(_ last: Session, weight: Double, settings: Settings, count: Int, uncapped: Bool = false) -> Target {
        let kind = settings.kind, step = kind.amountStep
        // With no weight to add, reps or seconds keep climbing past the top of the range.
        let cap = settings.increment > 0 && !uncapped ? settings.high : Int.max
        let atWeight = last.sets.filter { $0.weight == weight }.map(\.amount)

        // Start from last time. Sets that were lighter or missing start at the bottom of the range.
        var amounts = last.sets.map { $0.weight == weight ? $0.amount : settings.low }
        while amounts.count < count {
            amounts.append(last.sets.count < last.plannedSets ? settings.low : min(amounts.last ?? settings.low, cap))
        }
        amounts = Array(amounts.prefix(count))

        func raised(_ value: Int) -> Int { value >= cap ? value : min(cap, value + step) }
        let hadRoom = effort(last) { $0 >= 2 }
        let lowest = amounts.firstIndex(of: amounts.min()!)!
        if hadRoom {
            amounts = amounts.map(raised)
        } else {
            amounts[lowest] = raised(amounts[lowest])
        }

        let unit = kind == .timed ? "\(step) more seconds" : "one more rep"
        let lastText = "Last time: \(atWeight.map { Format.amount($0, kind: kind) }.joined(separator: ", "))"
            + (kind == .timed && weight == 0 ? "." : " at \(Format.weight(weight, kind: kind)).")
        let goal = settings.increment > 0
            ? "When all sets reach \(amountText(settings.high, kind)), \(kind == .assisted ? "the assistance comes down" : "the weight goes up")."
            : "There's no weight step, so keep building \(kind == .timed ? "time" : "reps")."
        let ask: String
        if last.sets.count < last.plannedSets {
            ask = "You did \(last.sets.count) of \(last.plannedSets) sets, so finish them all this time."
        } else if atWeight.count < last.sets.count {
            ask = "Only \(atWeight.count) of \(last.sets.count) sets were at that weight, so do them all there."
        } else if hadRoom {
            ask = "You had reps left on every set, so add \(unit) to each."
        } else {
            ask = "Get \(unit) on set \(lowest + 1)."
        }
        return Target(action: .addReps, weight: weight, amounts: amounts, reason: "\(lastText) \(ask) \(goal)")
    }

    // MARK: Plateau

    /// Counts sessions with no gain at the current weight. Any weight change starts the count again,
    /// because moving the weight is itself progress (or a deliberate reset).
    static func flatSessions(_ history: [Session], kind: ExerciseKind) -> Int {
        let sessions = history.filter { !$0.sets.isEmpty }
        guard let latest = sessions.first else { return 0 }
        let weight = workingWeight(latest, kind: kind)
        let run = sessions.prefix { workingWeight($0, kind: kind) == weight }.reversed()

        // At one weight, more reps in the best set is the same thing as a higher estimated 1RM.
        var bestSet = 0, bestTotal = 0, flat = 0
        for (index, session) in run.enumerated() {
            let top = best(session, at: weight)
            let total = session.sets.filter { $0.weight == weight }.reduce(0) { $0 + $1.amount }
            let gained = top > bestSet || total > bestTotal
            flat = index == 0 || gained ? 0 : flat + 1
            bestSet = max(bestSet, top)
            bestTotal = max(bestTotal, total)
        }
        return flat
    }

    private static func plateau(_ sessions: [Session], settings: Settings, bodyweight: Double?) -> Plateau? {
        let flat = flatSessions(sessions, kind: settings.kind)
        guard flat >= flatSessionLimit, let last = sessions.first else { return nil }
        let weight = workingWeight(last, kind: settings.kind)
        var result = Plateau(flatSessions: flat)
        if settings.increment > 0 {
            let moved = load(weight: weight, kind: settings.kind, bodyweight: bodyweight ?? last.bodyweight) ?? weight
            var steps = max(1, Int((moved * 0.1 / settings.increment).rounded()))
            // Added weight can be smaller than 10% of the total: then remove what there is.
            while steps > 1 && easier(weight, by: steps, settings) == nil { steps -= 1 }
            result.deloadWeight = easier(weight, by: steps, settings)
            if settings.kind != .timed {
                (result.newLow, result.newHigh) = settings.high <= 8 ? (8, 12) : settings.high <= 12 ? (5, 8) : (8, 12)
            }
        }
        return result
    }

    // MARK: Helpers

    private static func best(_ session: Session, at weight: Double) -> Int {
        session.sets.filter { $0.weight == weight }.map(\.amount).max() ?? 0
    }

    private static func harder(_ weight: Double, by steps: Int, _ settings: Settings) -> Double {
        let change = Double(steps) * settings.increment
        return settings.kind == .assisted ? max(0, weight - change) : weight + change
    }

    /// Nil when the weight cannot go any lower.
    private static func easier(_ weight: Double, by steps: Int, _ settings: Settings) -> Double? {
        let change = Double(steps) * settings.increment
        if settings.kind == .assisted { return weight + change }
        let result = weight - change
        return settings.kind.allowsZeroWeight ? (result >= 0 ? result : nil) : (result > 0 ? result : nil)
    }

    private static func setsText(_ count: Int) -> String { count == 1 ? "Your set" : "All \(count) sets" }
    private static func amountText(_ value: Int, _ kind: ExerciseKind) -> String {
        kind == .timed ? "\(value) seconds" : "\(value) reps"
    }
}
