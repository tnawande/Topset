import SwiftUI
import SwiftData

/// Big steppers for weight, reps and effort. Changes are kept however the sheet is closed.
struct SetEditor: View {
    let set: SetEntry
    let entry: WorkoutEntry
    let step: Double
    let onLog: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var weight = 0.0
    @State private var amount = 0.0
    @State private var repsLeft: Int?
    @State private var loaded = false
    @State private var skipSave = false

    private var kind: ExerciseKind { entry.kind }
    /// Effort only matters for straight sets, and "to failure" already answers it.
    private var asksEffort: Bool { self.set.type == .normal }
    private var needsWeight: Bool { entry.needsWeight(weight) }

    var body: some View {
        VStack(spacing: 18) {
            SetFields(kind: kind, step: step, asksEffort: asksEffort, startsFocused: entry.needsWeight(set.weight),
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
                Button(set.isDone ? "Save" : needsWeight ? "Enter a weight" : "Log set") {
                    save()
                    skipSave = true
                    if !set.isDone { onLog() }
                    dismiss()
                }
                .buttonStyle(PlateButtonStyle())
                .disabled(needsWeight || amount < 1)
            }
        }
        .padding(16)
        .padding(.top, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.surface)
        .presentationDetents([.height(asksEffort ? 420 : 330)])
        .presentationDragIndicator(.visible)
        .onAppear {
            guard !loaded else { return }
            (weight, amount, repsLeft, loaded) = (set.weight, Double(set.amount), set.repsLeft, true)
        }
        .onDisappear { if !skipSave { save() } }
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
    @Binding var weight: Double
    @Binding var amount: Double
    @Binding var repsLeft: Int?

    var body: some View {
        VStack(spacing: 18) {
            stepper(kind.weightLabel, $weight, step: step > 0 ? step : 5, decimals: true, focus: startsFocused)
            stepper(kind.amountLabel, $amount, step: Double(kind.amountStep), decimals: false)
            if asksEffort { effort }
        }
        .sensoryFeedback(.selection, trigger: weight)
        .sensoryFeedback(.selection, trigger: amount)
        .sensoryFeedback(.selection, trigger: repsLeft)
    }

    private func stepper(_ title: String, _ value: Binding<Double>, step: Double, decimals: Bool, focus: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.label).foregroundStyle(Color.dim)
            HStack(spacing: 10) {
                stepButton("minus", "Less") { value.wrappedValue = max(0, value.wrappedValue - step) }
                NumberField(value: value, label: title, allowsDecimals: decimals, startsFocused: focus)
                    .font(.numeral(54)).multilineTextAlignment(.center).foregroundStyle(Color.ink)
                    .frame(maxWidth: .infinity)
                stepButton("plus", "More") { value.wrappedValue += step }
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
