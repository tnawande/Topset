import SwiftUI
import SwiftData

/// Big steppers for weight, reps and effort. Changes are kept however the sheet is closed.
struct SetEditor: View {
    let set: SetEntry
    let entry: WorkoutEntry
    let exercise: Exercise?
    let onLog: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var weight = 0.0
    @State private var amount = 0.0
    @State private var repsLeft: Int?
    @State private var loaded = false
    @State private var skipSave = false
    @State private var editingBar = false
    @State private var weightRequest = 0
    @State private var amountRequest = 0

    private var kind: ExerciseKind { entry.kind }
    /// Effort only matters for straight sets, and "to failure" already answers it.
    private var asksEffort: Bool { self.set.type == .normal }
    private var missing: String? { entry.missing(weight: weight, amount: Int(amount)) }
    private var bar: PlateMath.Bar? { exercise?.bar }
    /// A machine might take plates or have a stack, so ask while it's still new.
    private var asksAboutPlates: Bool {
        guard let exercise, exercise.kind == .weighted, exercise.plateLoaded == nil, bar == nil else { return false }
        return entry.targetWeight == nil && ["machine", "e-z curl bar", "other"].contains(exercise.equipment)
    }

    var body: some View {
        ScrollView { content }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.surface)
            .presentationDetents([.height((asksEffort ? 420 : 330) + (bar != nil ? 190 : asksAboutPlates ? 50 : 0))])
            .presentationDragIndicator(.visible)
            .onAppear {
                guard !loaded else { return }
                (weight, amount, repsLeft, loaded) = (set.weight, Double(set.amount), set.repsLeft, true)
            }
            .onDisappear { if !skipSave { save() } }
            .sheet(isPresented: $editingBar) { if let exercise { StartingWeightEditor(exercise: exercise, turnsOn: asksAboutPlates) } }
    }

    private var content: some View {
        VStack(spacing: 18) {
            // With plates to tap, the keypad would only be in the way.
            SetFields(kind: kind, step: exercise?.increment ?? 5, asksEffort: asksEffort, startsFocused: entry.needsWeight(set.weight) && bar == nil,
                      bar: bar, asksAboutPlates: asksAboutPlates, editBar: { editingBar = true }, zeroWeightIsBlank: entry.needsWeight(0),
                      weightRequest: weightRequest, amountRequest: amountRequest,
                      weight: $weight, amount: $amount, repsLeft: $repsLeft)
            HStack(spacing: 10) {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    skipSave = true
                    dismiss()
                    WorkoutFlow(context: context).remove(set)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(QuietButtonStyle())
                .frame(width: 58)
                Button(missing.map { "Enter \($0)" } ?? (set.isDone ? "Save" : "Log set")) {
                    // Still blank: go to the first field that is.
                    guard missing == nil else {
                        if entry.needsWeight(weight) { weightRequest += 1 } else { amountRequest += 1 }
                        return
                    }
                    save()
                    skipSave = true
                    if !set.isDone { onLog() }
                    dismiss()
                }
                .buttonStyle(PlateButtonStyle())
            }
        }
        .padding(16)
        .padding(.top, 14)
    }

    private func save() {
        guard weight != set.weight || Int(amount) != set.amount || repsLeft != set.repsLeft else { return }
        WorkoutFlow(context: context).edit(set, weight: weight, amount: Int(amount), repsLeft: repsLeft)
    }
}

/// Steppers for weight, reps and effort, shared by the live workout and history.
struct SetFields: View {
    let kind: ExerciseKind
    let step: Double
    let asksEffort: Bool
    var startsFocused = false
    /// Adds plate buttons, for plate-loaded lifts in a live workout.
    var bar: PlateMath.Bar?
    var asksAboutPlates = false
    var editBar: () -> Void = {}
    var zeroWeightIsBlank = false
    /// Raise one of these to open the keypad for that number.
    var weightRequest = 0
    var amountRequest = 0
    @Binding var weight: Double
    @Binding var amount: Double
    @Binding var repsLeft: Int?
    @AppStorage(PlateMath.settingKey) private var plateSizes = PlateMath.settingDefault

    var body: some View {
        VStack(spacing: 18) {
            stepper(kind.weightLabel, less: { weight = max(0, weight - weightStep) },
                    more: { weight = max(bar?.weight ?? 0, weight + weightStep) }) {
                NumberField(value: $weight, label: kind.weightLabel, startsFocused: startsFocused, zeroIsBlank: zeroWeightIsBlank,
                            focusRequest: weightRequest)
            }
            if let bar { PlateLoader(bar: bar, sizes: PlateMath.decode(plateSizes), weight: $weight, editBar: editBar) }
            if asksAboutPlates {
                Button("Takes plates? Enter them per side", systemImage: "circle.circle", action: editBar)
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.plateText)
                    .frame(minHeight: 32)
            }
            stepper(kind.amountLabel, less: { amount = max(0, amount - Double(kind.amountStep)) },
                    more: { amount += Double(kind.amountStep) }) {
                NumberField(value: $amount, label: kind.amountLabel, allowsDecimals: false, zeroIsBlank: true, focusRequest: amountRequest)
            }
            if asksEffort { effort }
        }
        .sensoryFeedback(.selection, trigger: weight)
        .sensoryFeedback(.selection, trigger: amount)
        .sensoryFeedback(.selection, trigger: repsLeft)
    }

    private var weightStep: Double { step > 0 ? step : 5 }

    private func stepper(_ title: String, less: @escaping () -> Void, more: @escaping () -> Void,
                         @ViewBuilder field: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.label).foregroundStyle(Color.dim)
            HStack(spacing: 10) {
                stepButton("minus", "Less", action: less)
                field()
                    .font(.numeral(54)).multilineTextAlignment(.center).foregroundStyle(Color.ink)
                    .frame(maxWidth: .infinity)
                stepButton("plus", "More", action: more)
            }
        }
    }

    private func stepButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 24, weight: .bold)).foregroundStyle(Color.ink)
                .frame(width: 84, height: 64)
                .background(Color.raised, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    private var effort: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Reps left in the tank (optional)").font(.label).foregroundStyle(Color.dim)
            HStack(spacing: 8) {
                ForEach(0..<5) { value in
                    Button { repsLeft = repsLeft == value ? nil : value } label: {
                        Text(value == 4 ? "4+" : "\(value)")
                            .font(.numeral(22))
                            .foregroundStyle(repsLeft == value ? Color.onPlate : Color.ink)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(repsLeft == value ? Color.plate : Color.raised, in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(repsLeft == value ? .isSelected : [])
                }
            }
        }
    }
}
