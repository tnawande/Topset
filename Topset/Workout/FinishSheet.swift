import SwiftData
import SwiftUI

struct FinishSheet: View {
    let workout: Workout
    let close: (LiveWorkoutView.Ending) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var updateTemplate = false
    @State private var confirmDiscard = false

    private var working: [SetEntry] { workout.entries.flatMap(\.workingSets) }

    var body: some View {
        let done = working.filter(\.isDone).count
        let left = working.count - done
        let flow = WorkoutFlow(context: context)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.edge) {
                Text(done > 0 ? "Finish \(workout.name)?" : "Nothing logged yet").font(.display).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                if done > 0 {
                    WorkoutFigures(sets: done, time: Date.now.timeIntervalSince(workout.startedAt))
                    VStack(alignment: .leading, spacing: Space.medium) {
                        ForEach(workout.sortedEntries.filter { $0.workingSets.contains(where: \.isDone) }, id: \.uuid) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.exerciseName).font(.strong).foregroundStyle(Color.ink)
                                Text(entry.loggedText)
                                    .font(.subheadline).foregroundStyle(Color.dim)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    if left > 0 { Text("\(Format.count(left, "unlogged set")) will be left out.").foregroundStyle(Color.dim) }
                    if let template = flow.template(of: workout), flow.differsFromTemplate(workout) {
                        Toggle(isOn: $updateTemplate) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Save changes to \(template.name)").font(.strong)
                                Text("Use today's exercises, order and set counts next time.").font(.subheadline).foregroundStyle(Color.dim)
                            }
                        }
                        .tint(Color.plate)
                        .padding(Space.medium)
                        .background(Color.raised, in: .rect(cornerRadius: Radius.control))
                    }
                } else {
                    Text("Log a set first, or discard this workout.").foregroundStyle(Color.dim)
                }
                Button("Discard workout", role: .destructive) { confirmDiscard = true }
                    .buttonStyle(.text)
                    .frame(maxWidth: .infinity)
                    .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                        Button(done > 0 ? "Discard \(Format.count(done, "logged set"))" : "Discard workout", role: .destructive) { end(.discard) }
                    } message: { Text("This can't be undone.") }
            }
            .sheetPadding()
        }
        // Outside the scrolling part, so Finish is on screen however long the list is.
        .safeAreaInset(edge: .bottom) {
            AdaptiveStack {
                Button("Keep going") { dismiss() }.buttonStyle(.quiet(height: 58)).frame(maxWidth: done > 0 && !textSize.isAccessibilitySize ? 128 : nil)
                if done > 0 { Button("Finish workout") { end(.finish(updateTemplate: updateTemplate)) }.buttonStyle(.plate) }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, Space.small)
            .fadesOut(into: .surface)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicatorsFlash(onAppear: true)
        .background(Color.surface)
        .warns(when: confirmDiscard)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func end(_ ending: LiveWorkoutView.Ending) {
        dismiss()
        close(ending)
    }
}
