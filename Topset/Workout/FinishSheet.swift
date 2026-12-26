import SwiftData
import SwiftUI

struct FinishSheet: View {
    let workout: Workout
    let close: (LiveWorkoutView.Ending) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var updateTemplate = false
    @State private var confirmDiscard = false

    private var working: [SetEntry] { workout.entries.flatMap(\.workingSets) }

    var body: some View {
        let done = working.filter(\.isDone).count
        let left = working.count - done
        let minutes = Int(Date.now.timeIntervalSince(workout.startedAt) / 60)
        let flow = WorkoutFlow(context: context)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .firstTextBaseline, spacing: 28) {
                        figure("\(done)", done == 1 ? "working set" : "working sets")
                        figure("\(minutes)", minutes == 1 ? "minute" : "minutes")
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(workout.sortedEntries.filter { $0.workingSets.contains(where: \.isDone) }, id: \.uuid) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.exerciseName).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink)
                                Text(entry.workingSets.filter(\.isDone).map { LiveWorkoutView.describe($0, entry.kind) }.joined(separator: ", "))
                                    .font(.subheadline).foregroundStyle(Color.dim)
                            }
                        }
                    }
                    if left > 0 && done > 0 {
                        Text("\(left) unlogged \(left == 1 ? "set" : "sets") will be left out.").foregroundStyle(Color.dim)
                    }
                    if done > 0, let template = flow.template(of: workout), flow.differsFromTemplate(workout) {
                        Toggle(isOn: $updateTemplate) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Save changes to \(template.name)").fontWeight(.semibold)
                                Text("Use today's exercises, order and set counts next time.").font(.subheadline).foregroundStyle(Color.dim)
                            }
                        }
                        .tint(Color.plate)
                        .padding(14)
                        .background(Color.raised, in: .rect(cornerRadius: 14))
                    }
                    VStack(spacing: 10) {
                        if done > 0 {
                            Button("Finish workout") { end(.finish(updateTemplate: updateTemplate)) }.buttonStyle(PlateButtonStyle())
                        } else {
                            Text("Log a set first, or discard this workout.").foregroundStyle(Color.dim)
                        }
                        Button("Discard workout", role: .destructive) { confirmDiscard = true }
                            .foregroundStyle(.red).frame(maxWidth: .infinity, minHeight: 50)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.surface)
            .navigationTitle(workout.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Keep going") { dismiss() } } }
            .warns(when: confirmDiscard)
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard \(done) logged \(done == 1 ? "set" : "sets")", role: .destructive) { end(.discard) }
            } message: { Text("This can't be undone.") }
        }
        .presentationDetents([.medium, .large])
    }

    private func end(_ ending: LiveWorkoutView.Ending) {
        dismiss()
        close(ending)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value).font(.numeral(52)).foregroundStyle(Color.ink)
            Text(label).foregroundStyle(Color.dim)
        }
    }
}
