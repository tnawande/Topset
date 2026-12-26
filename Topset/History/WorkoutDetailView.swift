import SwiftData
import SwiftUI

/// One finished workout: every set, with editing and deleting.
struct WorkoutDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    /// A query, so the screen empties by itself when the workout is deleted.
    @Query private var found: [Workout]
    @State private var editing: SetEntry?
    /// Runs once the sheet is gone, so nothing on it reads a set that is being deleted.
    @State private var afterSheet: (() -> Void)?
    @State private var records: [UUID: [Records.Kind]] = [:]
    @State private var confirmDelete = false
    @State private var changes = 0

    private var store: HistoryStore { HistoryStore(context: context) }

    init(id: UUID) {
        _found = Query(filter: #Predicate { $0.uuid == id })
    }

    var body: some View {
        ScrollView {
            if let workout = found.first { content(workout) }
        }
        .background(Color.ground)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: changes) { if let workout = found.first { records = store.records(in: workout) } }
        .sheet(item: $editing, onDismiss: { afterSheet?(); afterSheet = nil }) { set in
            if let entry = set.entry {
                HistorySetEditor(set: set, entry: entry, step: context.exercise(entry.exerciseKey)?.increment ?? 5,
                                 isLastSet: store.isLastSet(set)) { change in
                    afterSheet = { apply(change, to: set) }
                }
            }
        }
        .sensoryFeedback(.success, trigger: changes)
    }

    private func apply(_ change: HistorySetEditor.Change, to set: SetEntry) {
        withAnimation(.snappy) {
            switch change {
            case .save(let weight, let amount, let repsLeft, let type):
                store.edit(set, weight: weight, amount: amount, repsLeft: repsLeft, type: type)
            case .delete:
                if store.isLastSet(set) { dismiss() }
                store.delete(set)
            }
        }
        changes += 1
    }

    private func content(_ workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.name).font(.title1).foregroundStyle(Color.ink)
                Text("\(workout.startedAt.formatted(.dateTime.weekday(.wide).month(.wide).day().year())) at \(workout.startedAt.formatted(date: .omitted, time: .shortened))")
                    .foregroundStyle(Color.dim)
            }
            if workout.isRest {
                Text("Rest day. Nothing to lift.").foregroundStyle(Color.dim)
            } else {
                WorkoutFigures(workout: workout)
            }
            if !workout.notes.isEmpty { Text(workout.notes).foregroundStyle(Color.ink) }
            VStack(spacing: 10) {
                ForEach(workout.sortedEntries, id: \.uuid) { entry in
                    EntryHistoryCard(entry: entry, note: context.exercise(entry.exerciseKey)?.notes ?? "", records: records) { editing = $0 }
                }
            }
            VStack(spacing: 6) {
                if !workout.entries.isEmpty {
                    Text("Tap a set to change or delete it.").font(.subheadline).foregroundStyle(Color.dim)
                }
                Button("Delete workout", role: .destructive) { confirmDelete = true }
                    .foregroundStyle(.red).frame(maxWidth: .infinity, minHeight: 50)
                    .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete workout", role: .destructive) {
                            dismiss()
                            store.delete(workout)
                        }
                    } message: {
                        Text(workout.isRest ? "This can't be undone."
                            : "\(Format.count(workout.entries.reduce(0) { $0 + $1.sets.count }, "set")) will be gone for good. Your targets and PRs are worked out again without them.")
                    }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Working sets and time, in large numerals.
struct WorkoutFigures: View {
    let workout: Workout
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 28) {
            figure("\(workout.doneWorkingSets)", workout.doneWorkingSets == 1 ? "working set" : "working sets")
            figure("\(max(1, Int(workout.duration / 60)))", workout.duration < 120 ? "minute" : "minutes")
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value).font(.numeral(52)).foregroundStyle(Color.ink)
            Text(label).foregroundStyle(Color.dim)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct EntryHistoryCard: View {
    let entry: WorkoutEntry
    /// The exercise's pinned note as it is now.
    let note: String
    let records: [UUID: [Records.Kind]]
    let edit: (SetEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(entry.exerciseName).font(.cardTitle).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            if !entry.notes.isEmpty { Text(entry.notes).foregroundStyle(Color.ink) }
            if !note.isEmpty { PinnedNote(text: note) }
            VStack(spacing: 0) {
                ForEach(entry.sortedSets, id: \.uuid) { set in
                    Button { edit(set) } label: { row(set) }.buttonStyle(.plain).accessibilityHint("Changes or deletes this set")
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: .rect(cornerRadius: 18))
    }

    private func row(_ set: SetEntry) -> some View {
        let kinds = records[set.uuid] ?? []
        return HStack(spacing: 10) {
            Text(entry.marker(of: set)).font(.numeral(18)).foregroundStyle(Color.dim)
                .frame(width: 32, height: 32).background(Color.raised, in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                Text(Format.set(weight: set.weight, amount: set.amount, kind: entry.kind))
                    .font(.numeral(26)).foregroundStyle(set.type == .warmup ? Color.dim : Color.ink)
                if !kinds.isEmpty {
                    Text("PR: " + kinds.map { $0.label(entry.kind) }.joined(separator: ", "))
                        .font(.label).foregroundStyle(Color.plateText)
                }
            }
            Spacer(minLength: 0)
            Text(detail(set)).font(.label).foregroundStyle(Color.dim)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.dim.opacity(0.7))
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func detail(_ set: SetEntry) -> String {
        if set.type != .normal { return set.type.label }
        return set.repsLeft.map { $0 == 0 ? "0 left, to failure" : $0 >= 4 ? "4+ left" : "\($0) left" } ?? ""
    }
}

extension WorkoutEntry {
    /// The set's number, or W, D or F.
    func marker(of set: SetEntry) -> String { set.type.letter ?? "\((targetSets.firstIndex { $0 === set } ?? 0) + 1)" }
}
