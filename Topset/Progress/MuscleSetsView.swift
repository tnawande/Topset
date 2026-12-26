import SwiftUI

/// Sets per muscle for one week. Tap a muscle to see which exercises it came from.
struct MuscleSetsView: View {
    let weeks: [ProgressStore.Week]
    let now: Date
    @State private var chosen: Date?
    @State private var open: Muscle?
    @ScaledMetric(relativeTo: .callout) private var nameWidth = 98
    @Environment(\.dynamicTypeSize) private var textSize

    /// Until you pick one, the latest week you trained, so a Sunday morning doesn't open on an empty page.
    private var index: Int {
        weeks.firstIndex { $0.start == chosen } ?? weeks.lastIndex { $0.sets > 0 } ?? weeks.count - 1
    }
    /// One scale for every week, so bars can be compared. Ten sets at least, so a light week looks light.
    private var scale: Double { max(10, weeks.flatMap(\.rows).map(\.total).max() ?? 0) }

    var body: some View {
        if weeks.indices.contains(index) {
            let week = weeks[index]
            VStack(alignment: .leading, spacing: Space.edge) {
                header(week)
                if week.rows.isEmpty {
                    Text(week.sets == 0 ? "No sets this week." : "None of these exercises has a muscle.").foregroundStyle(Color.dim).frame(minHeight: 60)
                }
                VStack(spacing: 0) { ForEach(week.rows) { row($0) } }
                if !week.rows.isEmpty {
                    note("Not trained", WeeklySets.untrained(week.rows).map(\.label).joined(separator: ", "))
                }
                if !week.unassigned.isEmpty {
                    note("Not counted", week.unassigned.joined(separator: ", ") + ". Pick a muscle for it under Exercises.")
                }
                Text("Each set counts 1 for a main muscle and ½ for a muscle that helps. Warm-ups aren't counted. Tap a muscle to see where its sets came from.")
                    .font(.subheadline).foregroundStyle(Color.dim)
            }
            .sensoryFeedback(.selection, trigger: chosen)
        }
    }

    private func header(_ week: ProgressStore.Week) -> some View {
        HStack(spacing: Space.tight) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Days.weekTitle(week.start, now: now)).font(.heading).foregroundStyle(Color.ink)
                Text(Format.count(week.sets, "working set")).font(.subheadline).foregroundStyle(Color.dim)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer()
            step("Previous week", "chevron.left", -1)
            step("Next week", "chevron.right", 1)
        }
    }

    private func step(_ label: String, _ symbol: String, _ by: Int) -> some View {
        Button(label, systemImage: symbol) {
            open = nil
            withAnimation(.app) { chosen = weeks[index + by].start }
        }
        .labelStyle(.iconOnly)
        .font(.strong)
        .foregroundStyle(weeks.indices.contains(index + by) ? Color.ink : Color.hairline)
        .frame(width: 44, height: 44)
        .contentShape(.rect)
        .disabled(!weeks.indices.contains(index + by))
    }

    private func row(_ row: WeeklySets.Row) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.app) { open = open == row.muscle ? nil : row.muscle }
            } label: {
                HStack(spacing: Space.medium) {
                    Text(row.muscle.label).font(.callout.weight(.medium)).foregroundStyle(Color.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: min(nameWidth, 160), alignment: .leading)
                    GeometryReader { space in
                        UnevenRoundedRectangle(bottomTrailingRadius: Radius.plate, topTrailingRadius: Radius.plate).fill(Color.plate)
                            .frame(width: max(4, space.size.width * row.total / scale), height: 16)
                            .frame(maxHeight: .infinity)
                    }
                    Text(Format.number(row.total)).numeral(.medium).foregroundStyle(Color.ink).frame(minWidth: 46, alignment: .trailing)
                }
                .frame(height: textSize.isAccessibilitySize ? 60 : 46)
                .contentShape(.rect)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.muscle.label), \(Format.number(row.total)) \(row.total == 1 ? "set" : "sets")")
            }
            .buttonStyle(.plain)
            .accessibilityHint(open == row.muscle ? "Hides the exercises" : "Shows the exercises")
            if open == row.muscle {
                VStack(spacing: Space.small) {
                    ForEach(row.sources) { source in
                        HStack(alignment: .firstTextBaseline) {
                            Text(source.name).foregroundStyle(Color.ink)
                            Spacer()
                            Text(source.isMain ? Format.count(source.sets, "set") : "\(Format.count(source.sets, "set")) × ½ = \(Format.number(source.worth))")
                                .foregroundStyle(Color.dim).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.subheadline)
                .padding(Space.medium)
                .background(Color.surface, in: .rect(cornerRadius: Radius.control))
                .padding(.bottom, Space.small)
                .transition(.opacity)
            }
        }
    }

    private func note(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
            Text(text).font(.subheadline).foregroundStyle(Color.dim)
        }
        .accessibilityElement(children: .combine)
    }
}
