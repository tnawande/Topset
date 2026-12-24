import SwiftData
import SwiftUI

/// One exercise in a live workout. Shows its sets when open and a single line when not.
struct EntryCard: View {
    struct Actions {
        let open: () -> Void
        let toggle: (SetEntry) -> Void
        let edit: (SetEntry) -> Void
        let effort: (SetEntry, Int?) -> Void
        let deleteSet: (SetEntry) -> Void
        let addSet: (_ warmup: Bool) -> Void
        let swap, settings, howTo, remove, deload, newRange: () -> Void
    }

    let entry: WorkoutEntry
    let isOpen: Bool
    let actions: Actions
    @Environment(\.modelContext) private var context
    @State private var last: [(weight: Double, amount: Int)] = []
    @State private var lastDate: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if isOpen {
                target
                if entry.plateauSessions > 0 { plateau }
                VStack(spacing: 0) {
                    let sets = entry.sortedSets
                    ForEach(sets, id: \.uuid) { set in
                        SetRow(set: set, kind: entry.kind, needsWeight: entry.needsWeight(set.weight), marker: marker(set), last: previous(set),
                               isNext: set === entry.nextSet, actions: actions)
                    }
                }
                HStack(spacing: 10) {
                    Button("Add set") { actions.addSet(false) }
                    Button("Add warm-up") { actions.addSet(true) }
                }
                .buttonStyle(QuietButtonStyle())
            }
        }
        .padding(14)
        .background(Color.surface, in: .rect(cornerRadius: 18))
        .contentShape(.rect)
        .onTapGesture { if !isOpen { actions.open() } }
        .task(id: entry.uuid) {
            let session = WorkoutFlow(context: context).history(entry.exerciseKey, limit: 1).first { $0.kindRaw == entry.kindRaw }
            last = session?.workingSets.filter(\.isDone).map { ($0.weight, $0.amount) } ?? []
            lastDate = session?.finishedAt
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.exerciseName)
                    .font(.cardTitle).foregroundStyle(entry.isComplete && !isOpen ? Color.dim : Color.ink)
                    .lineLimit(isOpen ? 2 : 1)
                if !isOpen {
                    Text(summary).font(.label).foregroundStyle(Color.dim).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isOpen ? .isHeader : .isButton)
            Spacer(minLength: 0)
            PlateProgress(entry: entry)
            Menu {
                Button("Swap exercise", systemImage: "arrow.left.arrow.right", action: actions.swap)
                Button("Rep range and increment", systemImage: "slider.horizontal.3", action: actions.settings)
                Button("How to do it", systemImage: "photo", action: actions.howTo)
                Button("Remove", systemImage: "trash", role: .destructive, action: actions.remove)
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.dim).frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel("Options for \(entry.exerciseName)")
        }
    }

    private var summary: String {
        let done = entry.workingSets.filter(\.isDone)
        if !done.isEmpty { return done.map { LiveWorkoutView.describe($0, entry.kind) }.joined(separator: ", ") }
        guard let weight = entry.targetWeight, let amount = entry.targetAmounts.first else { return "\(entry.workingSets.count) sets" }
        return "\(entry.workingSets.count) sets, \(Format.set(weight: weight, amount: amount, kind: entry.kind))"
    }

    private var target: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let weight = entry.targetWeight {
                Text(targetHeadline(weight)).font(.title2).foregroundStyle(Color.plateText)
            }
            Text(entry.targetReason).font(.system(size: 15)).foregroundStyle(Color.ink.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Target. \(entry.targetReason)")
    }

    private func targetHeadline(_ weight: Double) -> String {
        let text = Format.weight(weight, kind: entry.kind)
        let amounts = entry.targetAmounts.map { Format.amount($0, kind: entry.kind) }
        let same = Set(amounts).count == 1
        if entry.kind == .timed && weight == 0 { return same ? "\(amounts.count) × \(amounts[0])" : amounts.joined(separator: ", ") }
        return (text.prefix(1).uppercased() + text.dropFirst())
            + (same ? ", \(amounts.count) × \(amounts[0])" : " for \(amounts.joined(separator: ", "))")
    }

    private var plateau: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Stuck for \(entry.plateauSessions) sessions at this weight")
                .font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink)
            if entry.deloadWeight == nil && entry.plateauLow == nil {
                Text("Try a harder variation, or add a set.").font(.subheadline).foregroundStyle(Color.dim)
            }
            HStack(spacing: 8) {
                if let weight = entry.deloadWeight {
                    Button("Deload to \(Format.shortWeight(weight, kind: entry.kind))", action: actions.deload)
                }
                if let low = entry.plateauLow, let high = entry.plateauHigh {
                    Button("Try \(low)–\(high) reps", action: actions.newRange)
                }
            }
            .buttonStyle(QuietButtonStyle())
        }
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.plate.opacity(0.6), lineWidth: 1))
    }

    private func marker(_ set: SetEntry) -> String {
        set.isWarmup ? "W" : "\((entry.workingSets.firstIndex { $0 === set } ?? 0) + 1)"
    }

    private func previous(_ set: SetEntry) -> String? {
        guard !set.isWarmup, let index = entry.workingSets.firstIndex(where: { $0 === set }), last.indices.contains(index) else { return nil }
        return "Last \(Format.set(weight: last[index].weight, amount: last[index].amount, kind: entry.kind))"
    }
}

private struct SetRow: View {
    let set: SetEntry
    let kind: ExerciseKind
    let needsWeight: Bool
    let marker: String
    let last: String?
    let isNext: Bool
    let actions: EntryCard.Actions

    var body: some View {
        HStack(spacing: 10) {
            Text(marker).font(.numeral(20)).foregroundStyle(isNext ? Color.plateText : Color.dim).frame(width: 20)
            Button { actions.edit(set) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if kind != .timed || set.weight > 0 {
                            Text(needsWeight ? "–" : Format.shortWeight(set.weight, kind: kind)).font(.numeral(32))
                            Text("×").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.dim)
                        }
                        Text(Format.amount(set.amount, kind: kind)).font(.numeral(32))
                    }
                    .foregroundStyle(set.isWarmup ? Color.dim : Color.ink)
                    if let last { Text(last).font(.label).foregroundStyle(Color.dim) }
                }
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                .contentShape(.rect)
            }
            .accessibilityLabel("Set \(marker), \(needsWeight ? "no weight yet" : Format.weight(set.weight, kind: kind)), \(set.amount) \(kind.amountLabel.lowercased())")
            .accessibilityHint("Edits this set")
            if set.isDone && !set.isWarmup { effort }
            Button { actions.toggle(set) } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(set.isDone ? Color.onPlate : Color.dim)
                    .frame(width: 58, height: 48)
                    .background(set.isDone ? Color.plate : Color.raised, in: .rect(cornerRadius: 12))
                    .frame(minHeight: 58)
                    .contentShape(.rect)
            }
            // The checkmark symbol alone would read as "selected" on every row.
            .accessibilityRemoveTraits(set.isDone ? [] : .isSelected)
            .accessibilityLabel(set.isDone ? "Undo set \(marker)" : "Log set \(marker)")
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Delete set", systemImage: "trash", role: .destructive) { actions.deleteSet(set) }
        }
    }

    private var effort: some View {
        Menu {
            Picker("Reps left in the tank", selection: Binding(get: { set.repsLeft }, set: { actions.effort(set, $0) })) {
                Text("Not logged").tag(Int?.none)
                Text("0, to failure").tag(Int?.some(0))
                ForEach(1..<4) { Text("\($0) left").tag(Int?.some($0)) }
                Text("4 or more left").tag(Int?.some(4))
            }
        } label: {
            Text(set.repsLeft.map { $0 >= 4 ? "4+ left" : "\($0) left" } ?? "Effort")
                .font(.label).foregroundStyle(set.repsLeft == nil ? Color.dim : Color.ink)
                .frame(minWidth: 56, minHeight: 48)
                .contentShape(.rect)
        }
        .accessibilityLabel("Reps left in the tank")
        .accessibilityValue(set.repsLeft.map(String.init) ?? "Not logged")
    }
}

/// Progress drawn as plates sliding onto a bar: one plate per working set, yellow once done.
struct PlateProgress: View {
    let entry: WorkoutEntry
    var body: some View {
        let sets = entry.workingSets
        HStack(spacing: 3) {
            ForEach(sets, id: \.uuid) { set in
                RoundedRectangle(cornerRadius: 2)
                    .fill(set.isDone ? Color.plate : Color.raised)
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(set.isDone ? .clear : Color.dim.opacity(0.5), lineWidth: 1))
                    .frame(width: 7, height: 26)
            }
        }
        .padding(.horizontal, 7)
        .background { Capsule().fill(Color.dim.opacity(0.5)).frame(height: 3) }
        .accessibilityElement()
        .accessibilityLabel("\(sets.filter(\.isDone).count) of \(sets.count) sets done")
    }
}
