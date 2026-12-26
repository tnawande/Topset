import SwiftData
import SwiftUI

/// Shown after Finish, so there's no doubt the workout was kept.
struct WorkoutSavedSheet: View {
    let workout: Workout
    let open: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var records: [String] = []
    @State private var appeared = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.edge) {
                HStack(spacing: Space.medium) {
                    Image(systemName: "checkmark").font(.system(size: 20, weight: .heavy)).foregroundStyle(Color.onPlate)
                        .frame(width: 44, height: 44).background(Color.plate, in: .circle)
                        .scaleEffect(appeared ? 1 : 0.4)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Workout saved").font(.display).foregroundStyle(Color.ink)
                        Text(workout.name).foregroundStyle(Color.dim)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
                WorkoutFigures(sets: workout.doneWorkingSets, time: workout.duration)
                if !records.isEmpty {
                    VStack(alignment: .leading, spacing: Space.tight) {
                        Text(records.count == 1 ? "New PR" : "\(records.count) new PRs").font(.heading).foregroundStyle(Color.plate)
                        ForEach(records.prefix(4), id: \.self) { Text($0).font(.subheadline).foregroundStyle(Color.ink).lineLimit(2) }
                    }
                }
            }
            .sheetPadding()
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Space.small) {
                Button("See workout", action: open).buttonStyle(.plate)
                Button("Done") { dismiss() }.buttonStyle(.quiet)
            }
            .padding(.horizontal, 20)
            .background(Color.surface)
        }
        .background(Color.surface)
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.height(records.isEmpty ? 340 : 400 + CGFloat(min(records.count, 4)) * 22)])
        .presentationDragIndicator(.visible)
        .onAppear {
            let found = HistoryStore(context: context).records(in: workout)
            records = workout.sortedEntries.flatMap { entry in
                entry.sortedSets.filter { found[$0.uuid] != nil }.map { "\(entry.exerciseName), \(Format.set(weight: $0.weight, amount: $0.amount, kind: entry.kind))" }
            }
            withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .spring(duration: 0.4, bounce: 0.4)) { appeared = true }
        }
        .sensoryFeedback(.success, trigger: appeared)
    }
}
