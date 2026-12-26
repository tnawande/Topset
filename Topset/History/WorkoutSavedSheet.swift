import SwiftData
import SwiftUI

/// Shown after Finish, so there's no doubt the workout was kept.
struct WorkoutSavedSheet: View {
    let workout: Workout
    let open: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var records: [String] = []
    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark").font(.system(size: 20, weight: .heavy)).foregroundStyle(Color.onPlate)
                    .frame(width: 44, height: 44).background(Color.plate, in: .circle)
                    .scaleEffect(appeared ? 1 : 0.4)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Workout saved").font(.title1).foregroundStyle(Color.ink)
                    Text(workout.name).foregroundStyle(Color.dim)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            WorkoutFigures(workout: workout)
            if !records.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(records.count == 1 ? "New PR" : "\(records.count) new PRs").font(.title2).foregroundStyle(Color.plateText)
                    ForEach(records.prefix(4), id: \.self) { Text($0).font(.subheadline).foregroundStyle(Color.ink).lineLimit(1) }
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                Button("See workout", action: open).buttonStyle(PlateButtonStyle())
                Button("Done") { dismiss() }.buttonStyle(QuietButtonStyle())
            }
        }
        .padding(20)
        .padding(.top, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surface)
        .presentationDetents([.height(records.isEmpty ? 340 : 400 + CGFloat(min(records.count, 4)) * 22)])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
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
