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
        let setType: (SetEntry, SetType) -> Void
        let addSet: (SetType) -> Void
        let note, swap, settings, plates: () -> Void
        let rest: (Int) -> Void
        let howTo, remove, deload, newRange: () -> Void
    }

    let entry: WorkoutEntry
    let isOpen: Bool
    let actions: Actions
    @Environment(\.modelContext) private var context
    /// A query, not a one-off fetch, so edits to the pinned note show up straight away.
    @Query private var exercises: [Exercise]
    @AppStorage(SetType.warmupSetting) private var logsWarmups = false
    @AppStorage(PlateMath.settingKey) private var plateSizes = PlateMath.settingDefault
    @State private var last: [(type: SetType, weight: Double, amount: Int)] = []

    init(entry: WorkoutEntry, isOpen: Bool, actions: Actions) {
        (self.entry, self.isOpen, self.actions) = (entry, isOpen, actions)
        let key = entry.exerciseKey
        _exercises = Query(filter: #Predicate { $0.key == key })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if isOpen {
                if let note = exercises.first?.notes, !note.isEmpty {
                    Button(action: actions.note) { PinnedNote(text: note) }.buttonStyle(.plain).accessibilityHint("Edits the note")
                }
                target
                plateGuide
                if entry.plateauSessions > 0 { plateau }
                VStack(spacing: 0) {
                    let sets = entry.sortedSets
                    ForEach(sets, id: \.uuid) { set in
                        SetRow(set: set, kind: entry.kind, needsWeight: entry.needsWeight(set.weight), offersWarmup: logsWarmups, marker: entry.marker(of: set), last: previous(set),
                               isNext: set === entry.nextSet, actions: actions)
                    }
                }
                HStack(spacing: 8) {
                    Button("Add set") { actions.addSet(.normal) }
                    if logsWarmups { Button("Warm-up") { actions.addSet(.warmup) }.accessibilityLabel("Add warm-up") }
                    Button("Drop set") { actions.addSet(.drop) }.accessibilityLabel("Add drop set")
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
            last = session?.sortedSets.filter(\.isDone).map { ($0.type, $0.weight, $0.amount) } ?? []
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
                Button("Pinned note", systemImage: "pin", action: actions.note)
                Button("Swap exercise", systemImage: "arrow.left.arrow.right", action: actions.swap)
                Button("Rep range and increment", systemImage: "slider.horizontal.3", action: actions.settings)
                if entry.kind == .weighted {
                    Button("Plates and starting weight", systemImage: "circle.circle", action: actions.plates)
                }
                if let exercise = exercises.first {
                    Menu("Rest: \(Format.clock(exercise.restSeconds))", systemImage: "timer") {
                        Picker("Rest", selection: Binding(get: { exercise.restSeconds }, set: { actions.rest($0) })) {
                            ForEach(Self.restChoices(including: exercise.restSeconds), id: \.self) { Text(Format.clock($0)).tag($0) }
                        }
                    }
                }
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
        let count = entry.targetSets.count == 1 ? "1 set" : "\(entry.targetSets.count) sets"
        guard let weight = entry.targetWeight, let amount = entry.targetAmounts.first else { return count }
        return "\(count), \(Format.set(weight: weight, amount: amount, kind: entry.kind))"
    }

    static func restChoices(including current: Int) -> [Int] {
        Set([30, 45, 60, 75, 90, 105, 120, 150, 180, 210, 240, 300] + [current]).sorted()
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

    /// What to put on the bar for the next set. Tapping it opens the starting weight.
    @ViewBuilder private var plateGuide: some View {
        if let bar = exercises.first?.bar, let weight = entry.nextSet?.weight ?? entry.targetWeight, weight > 0 {
            Button(action: actions.plates) {
                Label(PlateMath.guide(for: weight, bar: bar, sizes: PlateMath.decode(plateSizes))
                      + (weight < bar.weight ? " Tap to set yours." : ""), systemImage: "circle.circle")
                    .font(.system(size: 15, weight: .medium)).monospacedDigit().foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(Color.raised, in: .rect(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Changes the starting weight")
        }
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

    private func previous(_ set: SetEntry) -> String? {
        // Match like with like: second straight set to second straight set, first drop to first drop.
        func group(_ type: SetType) -> SetType { type == .failure ? .normal : type }
        let kind = group(set.type)
        let last = last.filter { group($0.type) == kind }
        guard let index = entry.sortedSets.filter({ group($0.type) == kind }).firstIndex(where: { $0 === set }),
              last.indices.contains(index) else { return nil }
        return "Last \(Format.set(weight: last[index].weight, amount: last[index].amount, kind: entry.kind))"
    }
}

private struct SetRow: View {
    let set: SetEntry
    let kind: ExerciseKind
    let needsWeight: Bool
    let offersWarmup: Bool
    let marker: String
    let last: String?
    let isNext: Bool
    let actions: EntryCard.Actions

    var body: some View {
        HStack(spacing: 10) {
            typeMenu
            Button { actions.edit(set) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if kind != .timed || set.weight > 0 {
                            Text(needsWeight ? "–" : Format.shortWeight(set.weight, kind: kind)).font(.numeral(32))
                                .contentTransition(.numericText(value: set.weight))
                            Text("×").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.dim)
                        }
                        Text(set.amount == 0 ? "–" : Format.amount(set.amount, kind: kind)).font(.numeral(32))
                            .contentTransition(.numericText(value: Double(set.amount)))
                    }
                    .foregroundStyle(set.type == .warmup ? Color.dim : Color.ink)
                    if let last { Text(last).font(.label).foregroundStyle(Color.dim) }
                }
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                .contentShape(.rect)
            }
            .accessibilityLabel("\(spokenName), \(needsWeight ? "no weight yet" : Format.weight(set.weight, kind: kind)), \(set.amount == 0 ? "no" : "\(set.amount)") \(kind.amountLabel.lowercased())\(set.amount == 0 ? " yet" : "")")
            .accessibilityHint("Edits this set")
            if set.isDone && set.type == .normal { effort }
            Button { actions.toggle(set) } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 20, weight: .heavy))
                    .symbolEffect(.bounce, value: set.isDone)
                    .foregroundStyle(set.isDone ? Color.onPlate : Color.dim)
                    .frame(width: 58, height: 48)
                    .background(set.isDone ? Color.plate : Color.raised, in: .rect(cornerRadius: 12))
                    .frame(minHeight: 58)
                    .contentShape(.rect)
            }
            // The checkmark symbol alone would read as "selected" on every row.
            .accessibilityRemoveTraits(set.isDone ? [] : .isSelected)
            .accessibilityLabel((set.isDone ? "Undo " : "Log ") + spokenName)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Delete set", systemImage: "trash", role: .destructive) { actions.deleteSet(set) }
        }
    }

    private var spokenName: String {
        switch set.type {
        case .normal: "set \(marker)"
        case .failure: "set to failure"
        case .warmup, .drop: set.type.label.lowercased()
        }
    }

    private var typeMenu: some View {
        Menu {
            Picker("Set type", selection: Binding(get: { set.type }, set: { actions.setType(set, $0) })) {
                ForEach(SetType.choices(warmups: offersWarmup, for: set.type)) { Text($0.label).tag($0) }
            }
        } label: {
            Text(marker).font(.numeral(20))
                .foregroundStyle(isNext ? Color.plateText : Color.dim)
                .frame(width: 34, height: 34)
                .background(Color.raised, in: .circle)
                .frame(width: 40, height: 58)
                .contentShape(.rect)
        }
        .accessibilityLabel("Set type")
        .accessibilityValue(set.type.label)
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
                    .frame(width: 7, height: set.type == .drop ? 16 : 26)
            }
        }
        .padding(.horizontal, 7)
        .background { Capsule().fill(Color.dim.opacity(0.5)).frame(height: 3) }
        .accessibilityElement()
        .accessibilityLabel("\(sets.filter(\.isDone).count) of \(sets.count) sets done")
    }
}
