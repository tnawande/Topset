import Foundation

/// Personal records. They are worked out from the sets each time they are shown and never stored,
/// so editing or deleting a set can't leave an old record behind.
enum Records {
    enum Kind: String, Sendable {
        case heaviest, estimatedMax, most

        func label(_ kind: ExerciseKind) -> String {
            switch self {
            case .heaviest: kind == .assisted ? "least help" : "heaviest"
            case .estimatedMax: "best est. 1RM"
            case .most: kind == .timed ? "longest" : "most reps"
            }
        }
    }

    struct Session: Equatable, Sendable {
        struct Item: Equatable, Sendable {
            var id: UUID
            var weight: Double
            var amount: Int
        }
        /// Finished straight sets, without warm-ups and drop sets.
        var sets: [Item]
        var bodyweight: Double?
    }

    /// Records by set. A record has to beat every earlier session, so the first session never has one,
    /// and each session gives at most one set per kind.
    /// - Parameter sessions: every session of one exercise, oldest first.
    static func find(in sessions: [Session], kind: ExerciseKind) -> [UUID: [Kind]] {
        var found: [UUID: [Kind]] = [:]
        var earlier: [Session.Item] = []
        var bestMax: Double?

        func isHarder(_ a: Double, _ b: Double) -> Bool { kind == .assisted ? a < b : a > b }

        for session in sessions where !session.sets.isEmpty {
            let maxes = session.sets.map { set in
                OverloadEngine.oneRepMax(.init(weight: set.weight, amount: set.amount), kind: kind, bodyweight: session.bodyweight)
            }
            if !earlier.isEmpty {
                // Among sets at the new weight, the one with the most reps.
                let hardest = session.sets.max { a, b in
                    a.weight == b.weight ? a.amount < b.amount : isHarder(b.weight, a.weight)
                }!
                if hardest.amount > 0, earlier.allSatisfy({ isHarder(hardest.weight, $0.weight) }) {
                    found[hardest.id, default: []].append(.heaviest)
                }
                if let best = zip(session.sets, maxes).filter({ $0.1 != nil }).max(by: { $0.1! < $1.1! }), let previous = bestMax {
                    if best.1! > previous + 0.001 { found[best.0.id, default: []].append(.estimatedMax) }
                } else if maxes.allSatisfy({ $0 == nil }) {
                    // Holds, and bodyweight lifts without a bodyweight: more reps or time at this weight or harder.
                    let better = session.sets.filter { set in
                        let rivals = earlier.filter { !isHarder(set.weight, $0.weight) }
                        return !rivals.isEmpty && rivals.allSatisfy { set.amount > $0.amount }
                    }
                    if let most = better.max(by: { $0.amount < $1.amount }) { found[most.id, default: []].append(.most) }
                }
            }
            earlier += session.sets
            bestMax = (maxes.compactMap(\.self) + [bestMax].compactMap(\.self)).max()
        }
        return found
    }
}
