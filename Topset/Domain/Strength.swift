import Foundation

/// Strength over time in one exercise. Worked out from the sets each time it is shown and never stored,
/// so editing or deleting a set changes the chart by itself. Pure functions: no database, no UI.
enum Strength {
    struct Session: Identifiable, Equatable, Sendable {
        var id: UUID
        var date: Date
        /// Finished straight sets, without warm-ups and drop sets.
        var sets: [Records.Session.Item]
        var bodyweight: Double?
    }

    /// One session's best set. This is one dot on the chart.
    struct Point: Identifiable, Equatable, Sendable {
        var id: UUID
        var date: Date
        var best: Records.Session.Item
        var bodyweight: Double?
        /// Nil for timed holds, and for bodyweight lifts when no bodyweight was entered.
        var estimatedMax: Double?
    }

    /// What the chart's height means.
    enum Measure: Equatable, Sendable { case estimatedMax, reps, seconds }

    struct Dot: Identifiable, Equatable, Sendable {
        var point: Point
        var value: Double
        var id: UUID { point.id }
    }

    struct Summary: Equatable, Sendable {
        var kind: ExerciseKind
        /// Oldest first.
        var points: [Point]
        /// Nil when the sessions can't be compared with one number.
        var measure: Measure?

        var dots: [Dot] {
            guard let measure else { return [] }
            return points.compactMap { point in
                let value = measure == .estimatedMax ? point.estimatedMax : Double(point.best.amount)
                return value.map { Dot(point: point, value: $0) }
            }
        }
        /// From the first session to this one, between the whole numbers on screen, so the text always matches the dots.
        /// Nil for the first session, because one session isn't a change.
        func change(at id: UUID) -> Double? {
            guard let first = dots.first, first.id != id, let dot = dots.first(where: { $0.id == id }) else { return nil }
            return dot.value.rounded() - first.value.rounded()
        }
    }

    /// - Parameter sessions: oldest first.
    static func summary(_ sessions: [Session], kind: ExerciseKind) -> Summary {
        let points = sessions.compactMap { session -> Point? in
            guard let best = bestSet(session, kind: kind) else { return nil }
            return Point(id: session.id, date: session.date, best: best, bodyweight: session.bodyweight,
                         estimatedMax: estimate(best, kind: kind, bodyweight: session.bodyweight))
        }
        let measure: Measure?
        if points.contains(where: { $0.estimatedMax != nil }) {
            measure = .estimatedMax
        } else if Set(points.map(\.best.weight)).count == 1 {
            // Without a 1RM, reps or seconds only compare fairly at one weight.
            measure = kind == .timed ? .seconds : .reps
        } else {
            measure = nil
        }
        return Summary(kind: kind, points: points, measure: measure)
    }

    /// The set with the highest estimated 1RM. Without one, the hardest weight and then the most reps or seconds.
    static func bestSet(_ session: Session, kind: ExerciseKind) -> Records.Session.Item? {
        session.sets.filter { $0.amount > 0 }.max { a, b in
            if let x = estimate(a, kind: kind, bodyweight: session.bodyweight),
               let y = estimate(b, kind: kind, bodyweight: session.bodyweight) { return x < y }
            return a.weight == b.weight ? a.amount < b.amount : isHarder(b.weight, a.weight, kind)
        }
    }

    private static func estimate(_ set: Records.Session.Item, kind: ExerciseKind, bodyweight: Double?) -> Double? {
        OverloadEngine.oneRepMax(.init(weight: set.weight, amount: set.amount), kind: kind, bodyweight: bodyweight)
    }
    private static func isHarder(_ a: Double, _ b: Double, _ kind: ExerciseKind) -> Bool { kind == .assisted ? a < b : a > b }

    // MARK: Records as they stand

    struct Standing: Equatable, Sendable {
        var kind: Records.Kind
        var set: Records.Session.Item
        var date: Date
        var estimatedMax: Double?
    }

    /// The best you've ever done, with the date you first did it. The first session counts here.
    static func standing(_ sessions: [Session], kind: ExerciseKind) -> [Standing] {
        let all = sessions.flatMap { session in
            session.sets.filter { $0.amount > 0 }.map {
                Standing(kind: .heaviest, set: $0, date: session.date,
                         estimatedMax: estimate($0, kind: kind, bodyweight: session.bodyweight))
            }
        }
        // `reduce` rather than `max`, so a tie keeps the earlier set.
        func top(_ kind: Records.Kind, _ beats: (Standing, Standing) -> Bool) -> Standing? {
            guard var best = all.first else { return nil }
            for next in all.dropFirst() where beats(next, best) { best = next }
            best.kind = kind
            return best
        }
        var found: [Standing] = []
        if let max = top(.estimatedMax, { ($0.estimatedMax ?? 0) > ($1.estimatedMax ?? 0) + 0.001 }), max.estimatedMax != nil {
            found.append(max)
        } else if let most = top(.most, { $0.set.amount > $1.set.amount }) {
            found.append(most)
        }
        if let heaviest = top(.heaviest, { a, b in
            a.set.weight == b.set.weight ? a.set.amount > b.set.amount : isHarder(a.set.weight, b.set.weight, kind)
        }), heaviest.set.weight > 0 || kind == .assisted { found.append(heaviest) }
        return found
    }

    // MARK: Showing the sum

    /// The 1RM sum with your own numbers, e.g. "185 × (1 + 6 ÷ 30) = 222 lb".
    static func working(_ point: Point, kind: ExerciseKind) -> String? {
        guard let max = point.estimatedMax else { return nil }
        let weight = Format.number(point.best.weight), body = Format.number(point.bodyweight ?? 0)
        let load = switch kind {
        case .bodyweight where point.best.weight > 0: "(\(body) + \(weight))"
        case .assisted where point.best.weight > 0: "(\(body) − \(weight))"
        case .bodyweight, .assisted: body
        case .weighted, .dumbbell, .timed: weight
        }
        let result = max.formatted(.number.precision(.fractionLength(0...1)))
        return point.best.amount == 1 ? "\(load) × 1 rep = \(result) lb" : "\(load) × (1 + \(point.best.amount) ÷ 30) = \(result) lb"
    }

    // MARK: Chart labels

    /// Which dots get their own label: the latest, then earlier ones that have room.
    /// - Parameter gap: the share of the chart's width a label needs.
    static func labelled(_ dates: [Date], gap: Double) -> Set<Int> {
        guard let first = dates.first, let last = dates.last else { return [] }
        let span = last.timeIntervalSince(first)
        var kept: Set<Int> = [dates.count - 1], edge = 1.0
        guard span > 0 else { return kept }
        for index in dates.indices.dropLast().reversed() {
            let place = dates[index].timeIntervalSince(first) / span
            if edge - place >= gap { kept.insert(index); edge = place }
        }
        return kept
    }
}
