import Foundation

/// Counts hard sets per muscle. A set is worth 1 for each main muscle and half for each muscle that helps.
enum WeeklySets {
    static let helperShare = 0.5

    /// One exercise as it was done in one workout.
    struct Lift: Equatable, Sendable {
        var key: String
        var name: String
        var primary: [Muscle]
        var secondary: [Muscle]
        /// Finished sets, without warm-ups.
        var sets: Int
    }

    struct Source: Identifiable, Equatable, Sendable {
        var id: String
        var name: String
        var sets: Int
        var isMain: Bool
        var worth: Double { Double(sets) * (isMain ? 1 : WeeklySets.helperShare) }
    }

    struct Row: Identifiable, Equatable, Sendable {
        var muscle: Muscle
        /// What the total is made of, largest first.
        var sources: [Source]
        var id: Muscle { muscle }
        var total: Double { sources.reduce(0) { $0 + $1.worth } }
    }

    /// Trained muscles, most sets first. Ties keep the usual order of the muscles.
    static func rows(_ lifts: [Lift]) -> [Row] {
        var sources: [Muscle: [Source]] = [:]
        func add(_ lift: Lift, to muscle: Muscle, isMain: Bool) {
            if let index = sources[muscle]?.firstIndex(where: { $0.id == lift.key && $0.isMain == isMain }) {
                sources[muscle]![index].sets += lift.sets
            } else {
                sources[muscle, default: []].append(.init(id: lift.key, name: lift.name, sets: lift.sets, isMain: isMain))
            }
        }
        for lift in lifts where lift.sets > 0 {
            for muscle in Set(lift.primary) { add(lift, to: muscle, isMain: true) }
            // A muscle listed twice counts once, as a main muscle.
            for muscle in Set(lift.secondary).subtracting(lift.primary) { add(lift, to: muscle, isMain: false) }
        }
        let rows = Muscle.allCases.compactMap { muscle in
            sources[muscle].map { Row(muscle: muscle, sources: $0.enumerated().sorted {
                $0.element.worth == $1.element.worth ? $0.offset < $1.offset : $0.element.worth > $1.element.worth
            }.map(\.element)) }
        }
        return rows.enumerated().sorted {
            $0.element.total == $1.element.total ? $0.offset < $1.offset : $0.element.total > $1.element.total
        }.map(\.element)
    }

    static func untrained(_ rows: [Row]) -> [Muscle] {
        let trained = Set(rows.map(\.muscle))
        return Muscle.allCases.filter { !trained.contains($0) }
    }
}
