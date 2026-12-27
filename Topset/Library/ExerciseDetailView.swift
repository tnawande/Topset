import SwiftData
import SwiftUI

struct ExerciseDetailView: View {
    let key: String
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ExerciseLibrary.self) private var library
    @State private var editing = false

    var body: some View {
        if let exercise = context.exercise(key), !exercise.isHidden {
            content(exercise)
        } else {
            EmptyState("Exercise removed", "Past workouts still have its sets.")
        }
    }

    private var hasHistory: Bool { !WorkoutFlow(context: context).history(key, limit: 5).isEmpty }

    private func content(_ exercise: Exercise) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                if PhotoLoader.hasPhotos, !exercise.imageNames.isEmpty { MovementPhoto(names: exercise.imageNames) }
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(exercise.name).font(.display).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                    Text(exercise.primary.map(\.label).joined(separator: ", "))
                        .font(.name).foregroundStyle(Color.plate)
                    if !exercise.secondary.isEmpty {
                        Text("Also works " + exercise.secondary.map { $0.label.lowercased() }.joined(separator: ", "))
                            .font(.subheadline).foregroundStyle(Color.dim)
                    }
                }
                VStack(spacing: Space.small) {
                    settings(exercise)
                    if hasHistory {
                        NavigationLink { LiftProgressView(key: key) } label: {
                            HStack {
                                Label("Your progress", systemImage: "chart.line.uptrend.xyaxis")
                                Spacer()
                                RowChevron()
                            }
                            .padding(.horizontal, Space.small)
                        }
                        .buttonStyle(.quiet)
                    }
                }
                if !exercise.notes.isEmpty {
                    PinnedNote(text: exercise.notes)
                }
                if !exercise.instructions.isEmpty {
                    VStack(alignment: .leading, spacing: Space.medium) {
                        SectionTitle("How to do it")
                        ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: Space.medium) {
                                Text("\(index + 1)").numeral(.small).foregroundStyle(Color.dim).frame(minWidth: 18)
                                Text(step).foregroundStyle(Color.ink)
                            }
                        }
                    }
                }
            }
            .padding(Space.edge)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.ground)
        .titleOnScroll(exercise.name)
        .toolbar {
            Button(exercise.isFavourite ? "Remove from favourites" : "Add to favourites",
                   systemImage: exercise.isFavourite ? "star.fill" : "star") {
                exercise.isFavourite.toggle()
                context.commit()
                library.reload(context)
            }
            .sensoryFeedback(.selection, trigger: exercise.isFavourite)
            Button("Edit") { editing = true }
        }
        .sheet(isPresented: $editing) { ExerciseEditor(exercise: exercise) { _ in } }
    }

    private func settings(_ exercise: Exercise) -> some View {
        Button { editing = true } label: {
            AdaptiveStack(spacing: Space.small) {
                fact(exercise.kind == .timed ? "\(exercise.low)–\(exercise.high)s" : "\(exercise.low)–\(exercise.high)",
                     exercise.kind == .timed ? "range" : "rep range")
                fact(exercise.increment == 0 ? "None" : "\(Format.number(exercise.increment)) lb", "increment")
                fact(Format.clock(exercise.restSeconds), "rest")
                fact(exercise.kind.label, "logged as")
            }
            .padding(.horizontal, Space.small).padding(.vertical, Space.edge)
            .background(Color.surface, in: .rect(cornerRadius: Radius.card))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Edits these settings")
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).numeral(.medium).foregroundStyle(Color.ink)
            Text(label).font(.label).foregroundStyle(Color.dim)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Alternates between the start and end positions. Tap to pause.
struct MovementPhoto: View {
    let names: [String]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var paused = false

    var body: some View {
        ZStack {
            ForEach(Array(names.enumerated()), id: \.offset) { offset, name in
                ExercisePhoto(name: name, pixels: 1080).opacity(offset == index ? 1 : 0)
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Radius.card))
        .onTapGesture { reduceMotion ? (index = (index + 1) % names.count) : paused.toggle() }
        .task(id: paused) {
            guard names.count > 1, !paused, !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.2))
                if Task.isCancelled { return }
                withAnimation(.easeInOut(duration: 0.25)) { index = (index + 1) % names.count }
            }
        }
    }
}
