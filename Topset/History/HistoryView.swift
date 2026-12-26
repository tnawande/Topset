import SwiftData
import SwiftUI

/// Every finished workout, newest first, grouped by week.
struct HistoryView: View {
    @Binding var path: [UUID]
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var workouts: [Workout]
    private let clock = DayClock.shared

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(HistoryStore.weeks(workouts)) { week in
                        HStack(alignment: .firstTextBaseline) {
                            Text(Days.weekTitle(week.start, now: clock.now)).font(.title2).foregroundStyle(Color.ink)
                            Spacer()
                            Text(Format.count(week.workingSets, "working set")).font(.label).foregroundStyle(Color.dim)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 20)
                        .padding(.bottom, 4)
                        ForEach(week.workouts, id: \.uuid) { workout in
                            NavigationLink(value: workout.uuid) { row(workout) }.buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .overlay {
                if workouts.isEmpty {
                    ContentUnavailableView("No workouts yet", systemImage: "calendar",
                                           description: Text("Finish a workout and it shows up here."))
                }
            }
            .background(Color.ground)
            .navigationTitle("History")
            .navigationDestination(for: UUID.self) { WorkoutDetailView(id: $0) }
        }
    }

    private func row(_ workout: Workout) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(workout.name).font(.cardTitle).foregroundStyle(workout.isRest ? Color.dim : Color.ink).lineLimit(1)
                Text(Days.long(workout.startedAt)).font(.subheadline).foregroundStyle(Color.dim)
            }
            Spacer(minLength: 0)
            if !workout.isRest {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(Format.count(workout.doneWorkingSets, "set")).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink)
                    Text(Format.duration(workout.duration)).font(.subheadline).foregroundStyle(Color.dim)
                }
                .monospacedDigit()
            }
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.dim)
        }
        .frame(minHeight: 66)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.hairline).frame(height: 0.5) }
    }
}
