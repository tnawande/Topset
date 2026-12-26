import SwiftData
import SwiftUI

/// One exercise over time: the chart, records, a plateau if there is one, and every session.
struct LiftProgressView: View {
    let key: String
    @Environment(\.modelContext) private var context
    @State private var lift: ProgressStore.Lift?
    @State private var selected: UUID?

    var body: some View {
        ScrollView {
            if let lift { content(lift) }
        }
        .background(Color.ground)
        .titleOnScroll(lift?.name ?? "")
        .refreshesWithData { lift = ProgressStore(context: context).lift(key) }
        .overlay {
            if lift == nil {
                EmptyState("No sessions yet", "Finish a workout with this exercise and it shows up here.")
            }
        }
    }

    private func content(_ lift: ProgressStore.Lift) -> some View {
        VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: Space.edge) {
                Text(lift.name).font(.display).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                headline(lift)
                chart(lift)
            }
            if let plateau = lift.plateau { stuck(plateau, lift) }
            records(lift)
            // With one session everything about it is already above.
            if lift.summary.points.count > 1 { sessions(lift) }
            if let point = lift.summary.dots.last?.point, let sum = Strength.working(point, kind: lift.kind) { working(sum, point, lift) }
        }
        .padding(Space.edge)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Chart

    /// The latest session, or the one under your finger.
    @ViewBuilder private func headline(_ lift: ProgressStore.Lift) -> some View {
        let dots = lift.summary.dots
        if let dot = dots.first(where: { $0.id == selected }) ?? dots.last {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Format.number(dot.value.rounded())).numeral(.hero).foregroundStyle(Color.ink)
                        .contentTransition(.numericText(value: dot.value))
                    Text(lift.summary.unit).foregroundStyle(Color.dim)
                }
                Text("Best set \(text(dot.point.best, lift)) on \(Days.long(dot.point.date))").font(.subheadline).foregroundStyle(Color.ink)
                if dots.count > 1 { Text(change(dot, lift)).font(.subheadline).foregroundStyle(Color.dim) }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func change(_ dot: Strength.Dot, _ lift: ProgressStore.Lift) -> String {
        guard let change = lift.summary.change(at: dot.id), let first = lift.summary.dots.first else { return "Your first session" }
        let day = first.point.date.formatted(.dateTime.month(.abbreviated).day())
        if change == 0 { return "Level with your first session, \(day)" }
        let unit = lift.summary.measure == .seconds ? "seconds" : lift.summary.shortUnit
        return "\(change > 0 ? "Up" : "Down") \(Format.number(abs(change))) \(unit) since \(day)"
    }

    @ViewBuilder private func chart(_ lift: ProgressStore.Lift) -> some View {
        VStack(alignment: .leading, spacing: Space.medium) {
            if lift.summary.measure == nil {
                Text("These sets used different weights, so reps alone can't be compared. "
                    + (lift.kind == .timed ? "" : "Add your bodyweight in Settings and future sessions get an estimated 1RM."))
                    .foregroundStyle(Color.dim)
            } else {
                StrengthChart(summary: lift.summary, selected: $selected)
                if lift.summary.dots.count == 1 {
                    Text("One session so far. The line starts once there are two.").font(.subheadline).foregroundStyle(Color.dim)
                }
            }
        }
        .card()
    }

    // MARK: Plateau

    private func stuck(_ plateau: OverloadEngine.Plateau, _ lift: ProgressStore.Lift) -> some View {
        let options = [plateau.deloadWeight.map { "deload to \(Format.weight($0, kind: lift.kind))" },
                       plateau.newLow.flatMap { low in plateau.newHigh.map { "switch to \(low)–\($0) reps" } }].compactMap(\.self)
        return VStack(alignment: .leading, spacing: Space.tight) {
            StuckLabel(text: "Stuck for \(plateau.flatSessions) sessions at this weight")
            Text(options.isEmpty ? "Try a harder variation, or add a set."
                : "Next time you do this, you can \(options.joined(separator: " or ")) with one tap.")
                .font(.subheadline).foregroundStyle(Color.dim)
        }
        .outlined()
    }

    // MARK: Records and sessions

    private func records(_ lift: ProgressStore.Lift) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            SectionTitle("Records")
            ForEach(lift.standing, id: \.kind) { record in
                AdaptiveStack(spacing: Space.medium) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.kind.title(lift.kind)).font(.strong).foregroundStyle(Color.ink)
                        Text(detail(record, lift)).font(.subheadline).foregroundStyle(Color.dim)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    figure(record, lift).foregroundStyle(Color.ink).fixedSize()
                }
                .ruledRow()
            }
        }
    }

    @ViewBuilder private func figure(_ record: Strength.Standing, _ lift: ProgressStore.Lift) -> some View {
        if record.kind == .estimatedMax {
            pounds(record.estimatedMax ?? 0)
        } else {
            SetFigure(weight: record.set.weight, amount: record.set.amount, kind: lift.kind)
        }
    }
    private func pounds(_ value: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(Format.number(value.rounded())).numeral(.medium)
            Text("lb").font(.label).foregroundStyle(Color.dim)
        }
    }
    private func detail(_ record: Strength.Standing, _ lift: ProgressStore.Lift) -> String {
        let day = record.date.formatted(.dateTime.month(.abbreviated).day().year())
        return record.kind == .estimatedMax ? "\(text(record.set, lift)), \(day)" : day
    }

    private func sessions(_ lift: ProgressStore.Lift) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            SectionTitle("Every session")
            ForEach(lift.summary.points.reversed()) { point in
                AdaptiveStack(spacing: Space.medium) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(point.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())).foregroundStyle(Color.ink)
                        if let kinds = lift.sessionRecords[point.id] {
                            Text("PR: " + kinds.map { $0.label(lift.kind) }.joined(separator: ", ")).font(.label).foregroundStyle(Color.plate)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(alignment: .firstTextBaseline, spacing: Space.medium) {
                        SetFigure(weight: point.best.weight, amount: point.best.amount, kind: lift.kind).foregroundStyle(Color.ink)
                        if let max = point.estimatedMax { pounds(max).foregroundStyle(Color.dim).frame(minWidth: 62, alignment: .trailing) }
                    }
                    .fixedSize()
                }
                .ruledRow()
            }
            Text(lift.summary.measure == .estimatedMax ? "Best set, then estimated 1RM." : "Best set of each session.")
                .font(.subheadline).foregroundStyle(Color.dim).padding(.top, Space.small)
        }
    }

    // MARK: The sum

    private func working(_ sum: String, _ point: Strength.Point, _ lift: ProgressStore.Lift) -> some View {
        VStack(alignment: .leading, spacing: Space.small) {
            SectionTitle("The math")
            Text(sum).font(.name.monospacedDigit()).foregroundStyle(Color.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text("Weight × (1 + reps ÷ 30), using your best set."
                + (lift.kind == .bodyweight || lift.kind == .assisted ? " Your body is part of the load, so it's in the total." : "")
                + (point.best.amount > 12 ? " Above about 12 reps this estimate runs high, so read it as a trend." : ""))
                .font(.subheadline).foregroundStyle(Color.dim)
            NavigationLink("How every number is calculated") { NumbersExplained() }
                .buttonStyle(.text)
        }
    }

    private func text(_ set: Records.Session.Item, _ lift: ProgressStore.Lift) -> String {
        Format.set(weight: set.weight, amount: set.amount, kind: lift.kind)
    }
}

private extension Records.Kind {
    func title(_ kind: ExerciseKind) -> String {
        switch self {
        case .heaviest: kind == .assisted ? "Least assistance" : "Heaviest"
        case .estimatedMax: "Best estimated 1RM"
        case .most: kind == .timed ? "Longest" : "Most reps"
        }
    }
}
