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
        .navigationBarTitleDisplayMode(.inline)
        .refreshesWithData { lift = ProgressStore(context: context).lift(key) }
        .overlay {
            if lift == nil {
                ContentUnavailableView("No sessions yet", systemImage: "chart.line.uptrend.xyaxis",
                                       description: Text("Finish a workout with this exercise and it shows up here."))
            }
        }
    }

    private func content(_ lift: ProgressStore.Lift) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 14) {
                Text(lift.name).font(.title1).foregroundStyle(Color.ink)
                headline(lift)
                chart(lift)
            }
            if let plateau = lift.plateau { stuck(plateau, lift) }
            records(lift)
            // With one session everything about it is already above.
            if lift.summary.points.count > 1 { sessions(lift) }
            if let point = lift.summary.dots.last?.point, let sum = Strength.working(point, kind: lift.kind) { working(sum, point, lift) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Chart

    /// The latest session, or the one under your finger.
    @ViewBuilder private func headline(_ lift: ProgressStore.Lift) -> some View {
        let dots = lift.summary.dots
        if let dot = dots.first(where: { $0.id == selected }) ?? dots.last {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Format.number(dot.value.rounded())).font(.numeral(64)).foregroundStyle(Color.ink)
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
        VStack(alignment: .leading, spacing: 12) {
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
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: .rect(cornerRadius: 18))
    }

    // MARK: Plateau

    private func stuck(_ plateau: OverloadEngine.Plateau, _ lift: ProgressStore.Lift) -> some View {
        let options = [plateau.deloadWeight.map { "deload to \(Format.weight($0, kind: lift.kind))" },
                       plateau.newLow.flatMap { low in plateau.newHigh.map { "switch to \(low)–\($0) reps" } }].compactMap(\.self)
        return VStack(alignment: .leading, spacing: 4) {
            Label("Stuck for \(plateau.flatSessions) sessions at this weight", systemImage: "equal.circle.fill")
                .font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink)
            Text(options.isEmpty ? "Try a harder variation, or add a set."
                : "Next time you do this, you can \(options.joined(separator: " or ")) with one tap.")
                .font(.subheadline).foregroundStyle(Color.dim)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.plate.opacity(0.6), lineWidth: 1))
    }

    // MARK: Records and sessions

    private func records(_ lift: ProgressStore.Lift) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Records").font(.title2).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            ForEach(lift.standing, id: \.kind) { record in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.kind.title(lift.kind)).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.ink)
                        Text(detail(record, lift)).font(.subheadline).foregroundStyle(Color.dim)
                    }
                    Spacer()
                    Text(value(record, lift)).font(.numeral(26)).foregroundStyle(Color.ink)
                }
                .row(minHeight: 58)
            }
        }
    }

    private func value(_ record: Strength.Standing, _ lift: ProgressStore.Lift) -> String {
        record.kind == .estimatedMax ? "\(Format.number((record.estimatedMax ?? 0).rounded())) lb" : text(record.set, lift)
    }
    private func detail(_ record: Strength.Standing, _ lift: ProgressStore.Lift) -> String {
        let day = record.date.formatted(.dateTime.month(.abbreviated).day().year())
        return record.kind == .estimatedMax ? "\(text(record.set, lift)), \(day)" : day
    }

    private func sessions(_ lift: ProgressStore.Lift) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Every session").font(.title2).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            ForEach(lift.summary.points.reversed()) { point in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(point.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())).foregroundStyle(Color.ink)
                        if let kinds = lift.sessionRecords[point.id] {
                            Text("PR: " + kinds.map { $0.label(lift.kind) }.joined(separator: ", ")).font(.label).foregroundStyle(Color.plateText)
                        }
                    }
                    Spacer()
                    Text(text(point.best, lift)).font(.numeral(22)).foregroundStyle(Color.ink)
                    if let max = point.estimatedMax {
                        Text("\(Format.number(max.rounded())) lb").font(.numeral(22)).foregroundStyle(Color.dim).frame(width: 74, alignment: .trailing)
                    }
                }
                .row(minHeight: 50)
            }
            Text(lift.summary.measure == .estimatedMax ? "Best set, then estimated 1RM." : "Best set of each session.")
                .font(.subheadline).foregroundStyle(Color.dim).padding(.top, 6)
        }
    }

    // MARK: The sum

    private func working(_ sum: String, _ point: Strength.Point, _ lift: ProgressStore.Lift) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("The math").font(.title2).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            Text(sum).font(.system(size: 20, weight: .semibold).monospacedDigit()).foregroundStyle(Color.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text("Weight × (1 + reps ÷ 30), using your best set."
                + (lift.kind == .bodyweight || lift.kind == .assisted ? " Your body is part of the load, so it's in the total." : "")
                + (point.best.amount > 12 ? " Above about 12 reps this estimate runs high, so read it as a trend." : ""))
                .font(.subheadline).foregroundStyle(Color.dim)
            NavigationLink("How every number is calculated") { NumbersExplained() }
                .font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.plateText).frame(minHeight: 44)
        }
    }

    private func text(_ set: Records.Session.Item, _ lift: ProgressStore.Lift) -> String {
        Format.set(weight: set.weight, amount: set.amount, kind: lift.kind)
    }
}

private extension View {
    func row(minHeight: CGFloat) -> some View {
        padding(.vertical, 8)
            .frame(minHeight: minHeight)
            .accessibilityElement(children: .combine)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.hairline).frame(height: 0.5) }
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
