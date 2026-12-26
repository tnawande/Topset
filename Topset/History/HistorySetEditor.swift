import SwiftUI

/// Changes a set from a past workout. Unlike the live editor nothing is kept until you confirm it.
struct HistorySetEditor: View {
    enum Change { case save(weight: Double, amount: Int, repsLeft: Int?, type: SetType), delete }

    let set: SetEntry
    let entry: WorkoutEntry
    let step: Double
    let isLastSet: Bool
    let onChange: (Change) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @AppStorage(SetType.warmupSetting) private var logsWarmups = false
    @State private var weight: Double
    @State private var amount: Double
    @State private var repsLeft: Int?
    @State private var type: SetType
    @State private var confirmSave = false
    @State private var confirmDelete = false
    private let title: String
    private let before: String
    private let original: (weight: Double, amount: Int, repsLeft: Int?, type: SetType)

    init(set: SetEntry, entry: WorkoutEntry, step: Double, isLastSet: Bool, onChange: @escaping (Change) -> Void) {
        (self.set, self.entry, self.step, self.isLastSet, self.onChange) = (set, entry, step, isLastSet, onChange)
        original = (set.weight, set.amount, set.repsLeft, set.type)
        before = Format.set(weight: set.weight, amount: set.amount, kind: entry.kind)
        title = entry.exerciseName
        _weight = State(initialValue: set.weight)
        _amount = State(initialValue: Double(set.amount))
        _repsLeft = State(initialValue: set.repsLeft)
        _type = State(initialValue: set.type)
    }

    private var hasChanged: Bool { (weight, Int(amount)) != (original.weight, original.amount) || repsLeft != original.repsLeft || type != original.type }
    private var isValid: Bool { amount >= 1 && (weight > 0 || entry.kind.allowsZeroWeight) }
    private var after: String { Format.set(weight: weight, amount: Int(amount), kind: entry.kind) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.edge) {
                    Text(title).font(.heading).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                    Picker("Set type", selection: $type) {
                        ForEach(SetType.choices(warmups: logsWarmups, for: original.type)) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    SetFields(kind: entry.kind, step: step, asksEffort: type == .normal,
                              weight: $weight, amount: $amount, repsLeft: $repsLeft)
                    HStack(spacing: Space.small) {
                        Button("Delete set", systemImage: "trash", role: .destructive) { confirmDelete = true }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.quiet)
                            .frame(width: 60)
                            .warns(when: confirmDelete)
                            .confirmationDialog(isLastSet ? "Delete this workout?" : "Delete \(before)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                Button(isLastSet ? "Delete workout" : "Delete set", role: .destructive) { finish(.delete) }
                            } message: {
                                Text((isLastSet ? "This is its only set. " : "") + "This can't be undone. Your targets and PRs are worked out again.")
                            }
                        Button("Save changes") { confirmSave = true }
                            .buttonStyle(.plate)
                            .disabled(!hasChanged || !isValid)
                            .confirmationDialog(before == after ? "Save changes to this set?" : "Change \(before) to \(after)?",
                                                isPresented: $confirmSave, titleVisibility: .visible) {
                                Button("Save changes") {
                                    finish(.save(weight: weight, amount: Int(amount), repsLeft: repsLeft, type: type))
                                }
                            } message: { Text("Your targets and PRs are worked out again.") }
                    }
                }
                .padding(Space.edge)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.surface)
            .navigationTitle("Change set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents(textSize > .xLarge ? [.large] : [.height(type == .normal ? 590 : 500), .large])
        .interactiveDismissDisabled(hasChanged)
    }

    private func finish(_ change: Change) {
        onChange(change)
        dismiss()
    }
}
