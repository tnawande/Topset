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
    @Environment(\.dynamicTypeSize) private var textSize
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
        VStack(alignment: .leading, spacing: Space.medium) {
            header
            if isOpen {
                target
                VStack(alignment: .leading, spacing: 0) {
                    if let note = exercises.first?.notes, !note.isEmpty {
                        Button(action: actions.note) { PinnedNote(text: note) }.buttonStyle(.plain).accessibilityHint("Edits the note")
                    }
                    plateGuide
                }
                if entry.plateauSessions > 0 { plateau }
                VStack(spacing: 0) {
                    let sets = entry.sortedSets
                    ForEach(sets, id: \.uuid) { set in
                        SetRow(set: set, kind: entry.kind, needsWeight: entry.needsWeight(set.weight), offersWarmup: logsWarmups,
                               marker: entry.marker(of: set), last: previous(set), isNext: set === entry.nextSet, actions: actions)
                    }
                }
                AdaptiveStack {
                    Button("Add set") { actions.addSet(.normal) }
                    if logsWarmups { Button("Warm-up") { actions.addSet(.warmup) }.accessibilityLabel("Add warm-up") }
                    Button("Drop set") { actions.addSet(.drop) }.accessibilityLabel("Add drop set")
                }
                .buttonStyle(.quiet)
            }
        }
        .card()
        .contentShape(.rect)
        .onTapGesture { if !isOpen { actions.open() } }
        .task(id: entry.uuid) {
            let session = WorkoutFlow(context: context).history(entry.exerciseKey, limit: 1).first { $0.kindRaw == entry.kindRaw }
            last = session?.sortedSets.filter(\.isDone).map { ($0.type, $0.weight, $0.amount) } ?? []
        }
    }

    private var header: some View {
        AdaptiveStack {
            VStack(alignment: .leading, spacing: Space.tight) {
                Text(entry.exerciseName)
                    .font(.name).foregroundStyle(entry.isComplete && !isOpen ? Color.dim : Color.ink)
                if !isOpen {
                    Text(summary).font(.label).foregroundStyle(Color.dim).lineLimit(2)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isOpen ? .isHeader : .isButton)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                PlateProgress(entry: entry)
                if textSize.isAccessibilitySize { Spacer() }
                options
            }
        }
    }

    private var options: some View {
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
            Image(systemName: "ellipsis").font(.body.weight(.bold))
                .foregroundStyle(Color.dim).frame(width: 44, height: 44, alignment: .trailing).contentShape(.rect)
        }
        .tint(nil)
        .accessibilityLabel("Options for \(entry.exerciseName)")
    }

    private var summary: String {
        if entry.workingSets.contains(where: \.isDone) { return entry.loggedText }
        let count = Format.count(entry.targetSets.count, "set")
        guard let weight = entry.targetWeight, let amount = entry.targetAmounts.first else { return count }
        return "\(count), \(Format.set(weight: weight, amount: amount, kind: entry.kind))"
    }

    static func restChoices(including current: Int) -> [Int] {
        Set([30, 45, 60, 75, 90, 105, 120, 150, 180, 210, 240, 300] + [current]).sorted()
    }

    private var target: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            if let weight = entry.targetWeight {
                Text(targetHeadline(weight)).font(.heading).foregroundStyle(Color.plate)
            }
            Text(entry.targetReason).font(.subheadline).foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(["Target", entry.targetWeight.map(targetHeadline), entry.targetReason].compactMap(\.self).joined(separator: ". "))
    }

    /// What to put on the bar for the next set. Tapping it opens the starting weight.
    @ViewBuilder private var plateGuide: some View {
        if let bar = exercises.first?.bar, let weight = entry.nextSet?.weight ?? entry.targetWeight, weight > 0 {
            Button(action: actions.plates) {
                CueRow(icon: "circle.circle", text: PlateMath.guide(for: weight, bar: bar, sizes: PlateMath.decode(plateSizes))
                       + (weight < bar.weight ? " Tap to set yours." : ""))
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
        VStack(alignment: .leading, spacing: Space.small) {
            StuckLabel(text: "Stuck for \(entry.plateauSessions) sessions at this weight")
            if entry.deloadWeight == nil && entry.plateauLow == nil {
                Text("Try a harder variation, or add a set.").font(.subheadline).foregroundStyle(Color.dim)
            }
            AdaptiveStack {
                if let weight = entry.deloadWeight {
                    Button("Deload to \(Format.shortWeight(weight, kind: entry.kind))", action: actions.deload)
                }
                if let low = entry.plateauLow, let high = entry.plateauHigh {
                    Button("Try \(low)–\(high) reps", action: actions.newRange)
                }
            }
            .buttonStyle(.quiet)
        }
        .outlined()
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
        HStack(spacing: Space.small) {
            typeMenu
            AdaptiveStack(spacing: 0) {
                Button { actions.edit(set) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        SetFigure(weight: kind == .timed && set.weight == 0 ? nil : needsWeight ? "–" : Format.shortWeight(set.weight, kind: kind),
                                  amount: set.amount == 0 ? "–" : Format.amount(set.amount, kind: kind), size: .large)
                            .contentTransition(.numericText())
                            .foregroundStyle(set.type == .warmup ? Color.dim : Color.ink)
                        if let last { Text(last).font(.label).foregroundStyle(Color.dim).lineLimit(1) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                    .contentShape(.rect)
                }
                .accessibilityLabel("\(spokenName), \(spokenWeight), \(spokenAmount)")
                .accessibilityHint("Edits this set")
                if set.isDone && set.type == .normal { effort }
            }
            Button { actions.toggle(set) } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 20, weight: .heavy))
                    .symbolEffect(.bounce, value: set.isDone)
                    .foregroundStyle(set.isDone ? Color.onPlate : isNext ? Color.plate : Color.dim)
                    .frame(width: 60, height: 48)
                    .background(set.isDone ? Color.plate : Color.raised, in: .rect(cornerRadius: Radius.control))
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

    private var spokenWeight: String { needsWeight ? "no weight yet" : Format.weight(set.weight, kind: kind) }
    private var spokenAmount: String {
        let unit = kind.amountLabel.lowercased()
        return set.amount == 0 ? "no \(unit) yet" : "\(set.amount) \(unit)"
    }

    private var typeMenu: some View {
        Menu {
            Picker("Set type", selection: Binding(get: { set.type }, set: { actions.setType(set, $0) })) {
                ForEach(SetType.choices(warmups: offersWarmup, for: set.type)) { Text($0.label).tag($0) }
            }
        } label: {
            SetMarker(text: marker, isNext: isNext)
                .frame(width: 44, height: 58, alignment: .leading)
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

/// Progress drawn as plates on a bar: one per working set, yellow once done.
struct PlateProgress: View {
    let entry: WorkoutEntry
    var body: some View {
        let sets = entry.workingSets
        HStack(spacing: 3) {
            ForEach(sets, id: \.uuid) { Plate(isLoaded: $0.isDone, height: $0.type == .drop ? 16 : 26) }
        }
        .padding(.horizontal, 7)
        .background { Capsule().fill(Color.hairline).frame(height: 3) }
        .accessibilityElement()
        .accessibilityLabel("\(sets.filter(\.isDone).count) of \(sets.count) sets done")
    }
}
