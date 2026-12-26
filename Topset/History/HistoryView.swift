import SwiftData
import SwiftUI

/// Every finished workout, newest first, grouped by week.
struct HistoryView: View {
    @Binding var path: [UUID]
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var textSize
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var workouts: [Workout]
    private let clock = DayClock.shared

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(HistoryStore.weeks(workouts)) { week in
                        SectionTitle(Days.weekTitle(week.start, now: clock.now), trailing: Format.count(week.workingSets, "working set"))
                            .padding(.top, Space.section)
                            .padding(.bottom, Space.tight)
                        ForEach(week.workouts, id: \.uuid) { workout in
                            NavigationLink(value: workout.uuid) { row(workout) }.buttonStyle(.plain)
                        }
                    }
                }
                .padding([.horizontal, .bottom], Space.edge)
            }
            .contentMargins(.top, workouts.isEmpty ? 0 : -Space.edge, for: .scrollContent)
            .overlay { if workouts.isEmpty { EmptyState("No workouts yet", "Finish your first one and every set is kept here, to look back on or fix.") } }
            .background(Color.ground)
            .navigationTitle("History")
            .navigationDestination(for: UUID.self) { WorkoutDetailView(id: $0) }
        }
    }

    private func row(_ workout: Workout) -> some View {
        HStack(spacing: Space.medium) {
            AdaptiveStack(spacing: Space.medium) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.name).font(.name).foregroundStyle(workout.isRest ? Color.dim : Color.ink).lineLimit(2)
                    Text(Days.long(workout.startedAt)).font(.subheadline).foregroundStyle(Color.dim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !workout.isRest {
                    VStack(alignment: textSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                        Text(Format.count(workout.doneWorkingSets, "set")).font(.strong).foregroundStyle(Color.ink)
                        Text(Format.duration(workout.duration)).font(.subheadline).foregroundStyle(Color.dim)
                    }
                    .monospacedDigit()
                    .fixedSize()
                }
            }
            RowChevron()
        }
        .multilineTextAlignment(.leading)
        .ruledRow(minHeight: 68)
    }
}
