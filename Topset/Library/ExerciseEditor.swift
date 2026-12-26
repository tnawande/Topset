import SwiftData
import SwiftUI

/// Creates a custom exercise, or edits how an existing one is loaded and progressed.
struct ExerciseEditor: View {
    let exercise: Exercise?
    var suggestedName = ""
    /// Receives the exercise key after saving.
    let onSave: (String) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ExerciseLibrary.self) private var library

    @State private var name = ""
    @State private var equipment = "machine"
    @State private var kind = ExerciseKind.weighted
    @State private var low = 8
    @State private var high = 12
    @State private var increment = 5.0
    @State private var rest = 120
    @State private var primary: Set<Muscle> = []
    @State private var secondary: Set<Muscle> = []
    @State private var notes = ""
    @State private var plateLoaded: Bool?
    @State private var startingWeight: Double?
    @State private var confirmDelete = false
    @State private var loaded = false

    private var isNew: Bool { exercise == nil }
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !primary.isEmpty && low <= high && increment >= 0
    }

    var body: some View {
        NavigationStack {
            Form {
                if isNew || exercise?.isCustom == true {
                    Section {
                        TextField("Name, e.g. Hammer Strength Row", text: $name)
                        Picker("Equipment", selection: $equipment) {
                            ForEach(library.equipment, id: \.self) { Text($0.equipmentLabel).tag($0) }
                        }
                    }
                }
                Section {
                    Picker("Log as", selection: $kind) {
                        ForEach(ExerciseKind.allCases) { Text($0.label).tag($0) }
                    }
                } footer: { Text(kind.explanation) }

                Section {
                    Stepper(value: $low, in: kind.amountStep...(kind == .timed ? 600 : 50), step: kind.amountStep) {
                        amountRow("Bottom", low)
                    }
                    Stepper(value: $high, in: kind.amountStep...(kind == .timed ? 900 : 60), step: kind.amountStep) {
                        amountRow("Top", high)
                    }
                } header: { Text(kind == .timed ? "Time range" : "Rep range") } footer: {
                    Text("When every set reaches the top, Topset moves the weight and starts again at the bottom.")
                }

                if kind == .weighted {
                    PlateSettings(name: name, equipment: equipment, plateLoaded: $plateLoaded, startingWeight: $startingWeight)
                }

                Section {
                    HStack {
                        Text(kind == .assisted ? "Assistance step" : "Increment")
                        Spacer()
                        NumberField(value: $increment, label: "Increment in pounds")
                            .multilineTextAlignment(.trailing).font(.numeral(22)).frame(width: 90)
                        Text("lb").foregroundStyle(Color.dim)
                    }
                    HStack(spacing: 8) {
                        ForEach([0, 2.5, 5, 10, 15], id: \.self) { value in
                            Button { increment = value } label: {
                                Text(value == 0 ? "None" : Format.number(value))
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(increment == value ? Color.onPlate : Color.ink)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(increment == value ? Color.plate : Color.raised, in: .capsule)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                } footer: {
                    Text("The smallest jump this exercise allows. Choose None to progress by \(kind == .timed ? "time" : "reps") only.")
                }

                Section {
                    Stepper(value: $rest, in: 15...600, step: 15) {
                        HStack {
                            Text("Rest")
                            Spacer()
                            Text(Format.clock(rest)).font(.numeral(22))
                        }
                    }
                }

                Section {
                    muscleRow("Main muscles", $primary, blocked: [])
                    muscleRow("Also works", $secondary, blocked: primary)
                } footer: { Text("Main muscles count as one set, the others as half a set.") }

                Section { TextField("Pinned note: seat height, grip, cues", text: $notes, axis: .vertical) }

                if exercise?.isCustom == true {
                    Section { Button("Delete exercise", role: .destructive) { confirmDelete = true } }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle(isNew ? "New exercise" : exercise?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!canSave) }
            }
            .warns(when: confirmDelete)
            .confirmationDialog("Delete this exercise?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    exercise?.isHidden = true
                    context.commit()
                    library.reload(context)
                    dismiss()
                }
            } message: { Text("Past workouts keep their sets.") }
            .onAppear(perform: load)
            .onChange(of: kind) { old, new in
                // Seconds and reps need different ranges.
                guard loaded, (old == .timed) != (new == .timed) else { return }
                (low, high) = new == .timed ? (30, 60) : (8, 12)
            }
            .onChange(of: low) { if high < low { high = low } }
            .onChange(of: high) { if low > high { low = high } }
            .onChange(of: primary) { secondary.subtract(primary) }
        }
        .preferredColorScheme(.dark)
    }

    private func amountRow(_ title: String, _ value: Int) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(Format.amount(value, kind: kind)).font(.numeral(22))
        }
    }

    private func muscleRow(_ title: String, _ selection: Binding<Set<Muscle>>, blocked: Set<Muscle>) -> some View {
        NavigationLink {
            List(Muscle.allCases.filter { !blocked.contains($0) }) { muscle in
                Button {
                    if selection.wrappedValue.remove(muscle) == nil { selection.wrappedValue.insert(muscle) }
                } label: {
                    HStack {
                        Text(muscle.label).foregroundStyle(Color.ink)
                        Spacer()
                        if selection.wrappedValue.contains(muscle) {
                            Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(Color.plateText)
                        }
                    }
                    .frame(minHeight: 36).contentShape(.rect)
                }
                .accessibilityAddTraits(selection.wrappedValue.contains(muscle) ? .isSelected : [])
            }
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle(title)
        } label: {
            LabeledContent(title) {
                Text(selection.wrappedValue.isEmpty ? "Choose" : ordered(selection.wrappedValue).map(\.label).joined(separator: ", "))
            }
        }
    }

    private func ordered(_ muscles: Set<Muscle>) -> [Muscle] { Muscle.allCases.filter(muscles.contains) }

    private func load() {
        guard !loaded else { return }
        if let exercise {
            name = exercise.name; equipment = exercise.equipment; kind = exercise.kind
            low = exercise.low; high = exercise.high; increment = exercise.increment; rest = exercise.restSeconds
            primary = Set(exercise.primary); secondary = Set(exercise.secondary); notes = exercise.notes
            plateLoaded = exercise.plateLoaded; startingWeight = exercise.startingWeight
        } else {
            name = suggestedName
        }
        // Let the assignments above settle before reacting to a change of kind.
        Task { loaded = true }
    }

    private func save() {
        let target = exercise ?? Exercise(key: "custom-\(UUID().uuidString)", name: "")
        if exercise == nil {
            target.isCustom = true
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        target.equipment = equipment
        target.kind = kind
        target.low = low
        target.high = high
        target.increment = increment
        target.restSeconds = rest
        // Keep the original order of muscles that were already listed.
        target.primary = target.primary.filter(primary.contains) + ordered(primary.subtracting(target.primary))
        target.secondary = target.secondary.filter(secondary.contains) + ordered(secondary.subtracting(target.secondary))
        target.notes = notes
        (target.plateLoaded, target.startingWeight) = (plateLoaded, startingWeight)
        context.commit()
        library.reload(context)
        dismiss()
        onSave(target.key)
    }
}
