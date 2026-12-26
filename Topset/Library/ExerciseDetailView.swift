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
            ContentUnavailableView("Exercise removed", systemImage: "trash")
        }
    }

    private var hasHistory: Bool { !WorkoutFlow(context: context).history(key, limit: 5).isEmpty }

    private func content(_ exercise: Exercise) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !exercise.imageNames.isEmpty { MovementPhoto(names: exercise.imageNames) }
                VStack(alignment: .leading, spacing: 6) {
                    Text(exercise.name).font(.title1).foregroundStyle(Color.ink)
                    Text(exercise.primary.map(\.label).joined(separator: ", "))
                        .font(.cardTitle).foregroundStyle(Color.plateText)
                    if !exercise.secondary.isEmpty {
                        Text("Also works " + exercise.secondary.map { $0.label.lowercased() }.joined(separator: ", "))
                            .font(.subheadline).foregroundStyle(Color.dim)
                    }
                }
                settings(exercise)
                if hasHistory {
                    NavigationLink { LiftProgressView(key: key) } label: {
                        HStack {
                            Label("Your progress", systemImage: "chart.line.uptrend.xyaxis")
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.dim)
                        }
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(QuietButtonStyle())
                }
                if !exercise.notes.isEmpty {
                    PinnedNote(text: exercise.notes)
                }
                if !exercise.instructions.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("How to do it").font(.title2).foregroundStyle(Color.ink)
                        ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text("\(index + 1)").font(.numeral(20)).foregroundStyle(Color.dim).frame(width: 18)
                                Text(step).foregroundStyle(Color.ink)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.ground)
        .navigationBarTitleDisplayMode(.inline)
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
            HStack(alignment: .top, spacing: 0) {
                fact(exercise.kind == .timed ? "\(exercise.low)–\(exercise.high)s" : "\(exercise.low)–\(exercise.high)",
                     exercise.kind == .timed ? "range" : "rep range")
                fact(exercise.increment == 0 ? "None" : "\(Format.number(exercise.increment)) lb", "increment")
                fact(Format.clock(exercise.restSeconds), "rest")
                fact(exercise.kind.label, "logged as")
            }
            .padding(.vertical, 14)
            .background(Color.surface, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Edits these settings")
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.numeral(24)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.label).foregroundStyle(Color.dim)
        }
        .frame(maxWidth: .infinity)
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
        .clipShape(.rect(cornerRadius: 16))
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
