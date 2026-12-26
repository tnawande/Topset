import SwiftData
import SwiftUI

/// Builds a total from the plates on one side: tap a size to add it, tap a loaded plate to take it off.
struct PlateLoader: View {
    let bar: PlateMath.Bar
    let sizes: [Double]
    @Binding var weight: Double
    let editBar: () -> Void
    @State private var plates: [Double] = []
    /// True once plates were tapped. What's on the bar is then the truth, and the total follows it.
    @State private var isBuilt = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Plates on each side").font(.label).foregroundStyle(Color.dim)
                Spacer()
                Button(action: editBar) {
                    Label("\(Format.number(bar.weight)) lb \(bar.noun)", systemImage: "pencil")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.plateText)
                        .frame(minHeight: 32).contentShape(.rect)
                }
                .accessibilityLabel("Starting weight, \(Format.number(bar.weight)) pounds")
                .accessibilityHint("Changes what the empty \(bar.noun) weighs")
            }
            sleeve
            HStack(spacing: 6) {
                ForEach(sizes, id: \.self) { size in
                    Button { change { plates.append(size); plates.sort(by: >) } } label: {
                        Text(Format.number(size)).font(.numeral(20)).foregroundStyle(Color.ink)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(Color.raised, in: .rect(cornerRadius: 12))
                    }
                    .accessibilityLabel("Add a \(Format.number(size)) to each side")
                }
            }
            Text(caption).font(.system(size: 15)).monospacedDigit().foregroundStyle(Color.ink.opacity(0.85))
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
        .onAppear { read() }
        .onChange(of: weight) { if PlateMath.total(bar: bar.weight, plates: plates) != weight { isBuilt = false; read() } }
        .onChange(of: bar) { if isBuilt { weight = PlateMath.total(bar: bar.weight, plates: plates) } else { read() } }
        .onChange(of: sizes) { if !isBuilt { read() } }
    }

    /// One end of the bar, with the plates drawn to scale.
    private var sleeve: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 3) {
                Button { change { plates = [] } } label: {
                    Text(plates.isEmpty && !isEmptyBar ? "Just the \(bar.noun)" : bar.noun.capitalized)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isEmptyBar ? Color.onPlate : Color.ink)
                        .padding(.horizontal, 10).frame(height: 30)
                        .background(isEmptyBar ? Color.plate : Color.raised, in: .rect(cornerRadius: 6))
                        .frame(height: 60).contentShape(.rect)
                }
                .disabled(bar.weight == 0 && plates.isEmpty)
                .accessibilityLabel("Empty \(bar.noun)")
                ForEach(Array(plates.enumerated()), id: \.offset) { index, size in
                    Button { change { plates.remove(at: index) } } label: {
                        Text(Format.number(size)).font(.numeral(15)).foregroundStyle(Color.onPlate)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width: 32, height: Self.height(size))
                            .background(Color.plate, in: .rect(cornerRadius: 5))
                            .frame(height: 60).contentShape(.rect)
                    }
                    .accessibilityLabel("Take off a \(Format.number(size))")
                }
            }
            .background(alignment: .leading) { Capsule().fill(Color.dim.opacity(0.5)).frame(height: 6) }
            .padding(.trailing, 24)
        }
        .frame(height: 60)
        .animation(.snappy(duration: 0.2), value: plates)
    }

    private var isEmptyBar: Bool { plates.isEmpty && weight == bar.weight && weight > 0 }

    private var caption: String {
        weight == 0 ? "Tap the plates on one side, or type the total above." : PlateMath.guide(for: weight, bar: bar, sizes: sizes, plates: isBuilt ? plates : nil)
    }

    private static func height(_ size: Double) -> CGFloat {
        switch size {
        case 45...: 58
        case 35...: 52
        case 25...: 46
        case 10...: 38
        case 5...: 32
        default: 26
        }
    }

    private func change(_ edit: () -> Void) {
        edit()
        isBuilt = true
        weight = PlateMath.total(bar: bar.weight, plates: plates)
    }

    private func read() {
        plates = weight > 0 ? PlateMath.load(for: weight, bar: bar.weight, sizes: sizes)?.plates ?? [] : []
    }
}

/// Which exercises take plates, and what they weigh empty. Shared by the exercise editor and its own small sheet.
struct PlateSettings: View {
    let name: String
    let equipment: String
    @Binding var plateLoaded: Bool?
    @Binding var startingWeight: Double?
    var header = "Plates"

    private var usual: Double? { Exercise.usualBar(name: name, equipment: equipment) }
    private var isOn: Binding<Bool> { Binding(get: { plateLoaded ?? (usual != nil) }, set: { plateLoaded = $0 }) }
    private var weight: Binding<Double> { Binding(get: { startingWeight ?? usual ?? 0 }, set: { startingWeight = $0 }) }

    var body: some View {
        Section {
            Toggle("Loaded with plates", isOn: isOn).tint(Color.plate)
            if isOn.wrappedValue {
                HStack {
                    Text("Starting weight")
                    Spacer()
                    NumberField(value: weight, label: "Starting weight in pounds")
                        .multilineTextAlignment(.trailing).font(.numeral(22)).frame(width: 90)
                    Text("lb").foregroundStyle(Color.dim)
                }
                HStack(spacing: 8) {
                    choice("Barbell 45", 45)
                    choice("Smith 35", 35)
                    choice("None", 0)
                }
                .buttonStyle(.plain)
            }
        } header: { Text(header) } footer: {
            Text(isOn.wrappedValue
                ? "What the bar or machine weighs with no plates on. Smith machines and sleds vary, so check yours. Changing it never changes past workouts."
                : "Turn this on to enter plates per side and see what to load.")
        }
    }

    private func choice(_ title: String, _ value: Double) -> some View {
        Button { weight.wrappedValue = value } label: {
            Text(title).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(weight.wrappedValue == value ? Color.onPlate : Color.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(weight.wrappedValue == value ? Color.plate : Color.raised, in: .capsule)
        }
    }
}

struct StartingWeightEditor: View {
    let exercise: Exercise
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var plateLoaded: Bool?
    @State private var startingWeight: Double?

    /// - Parameter turnsOn: opens with plates already switched on, for an exercise that hasn't been asked about yet.
    init(exercise: Exercise, turnsOn: Bool = false) {
        self.exercise = exercise
        _plateLoaded = State(initialValue: exercise.plateLoaded ?? (turnsOn ? true : nil))
        _startingWeight = State(initialValue: exercise.startingWeight)
    }

    var body: some View {
        NavigationStack {
            Form {
                PlateSettings(name: exercise.name, equipment: exercise.equipment, plateLoaded: $plateLoaded, startingWeight: $startingWeight, header: exercise.name)
            }
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle("Starting weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        (exercise.plateLoaded, exercise.startingWeight) = (plateLoaded, startingWeight)
                        context.commit()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}
