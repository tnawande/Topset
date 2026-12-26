import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("bodyweight") private var bodyweight = 0.0
    @AppStorage(SetType.warmupSetting) private var logsWarmups = false
    @AppStorage(PlateMath.settingKey) private var plateSizes = PlateMath.settingDefault

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Bodyweight")
                        Spacer()
                        NumberField(value: $bodyweight, label: "Bodyweight in pounds")
                            .multilineTextAlignment(.trailing).font(.numeral(22)).frame(width: 90)
                        Text("lb").foregroundStyle(Color.dim)
                    }
                } footer: {
                    Text("Used to estimate your 1RM on pull-ups, dips and assisted machines. Leave it at 0 to skip that.")
                }
                RestSection()
                Section {
                    HStack(spacing: 6) {
                        ForEach(PlateMath.allSizes, id: \.self) { size in
                            let sizes = PlateMath.decode(plateSizes), isOn = sizes.contains(size)
                            Button {
                                plateSizes = PlateMath.encode(isOn ? sizes.filter { $0 != size } : sizes + [size])
                            } label: {
                                Text(Format.number(size)).font(.numeral(18)).lineLimit(1).minimumScaleFactor(0.7)
                                    .foregroundStyle(isOn ? Color.onPlate : Color.dim)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(isOn ? Color.plate : Color.raised, in: .rect(cornerRadius: 10))
                            }
                            .accessibilityLabel("\(Format.number(size)) pound plates")
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                        }
                    }
                    .buttonStyle(.plain)
                    .sensoryFeedback(.selection, trigger: plateSizes)
                } header: { Text("Plates at your gym") } footer: {
                    Text("Used to show what to load on each side.")
                }
                Section {
                    Toggle("Log warm-up sets", isOn: $logsWarmups).tint(Color.plate)
                } footer: {
                    Text("Adds a Warm-up button to your workouts. Warm-ups never count toward targets. Any you've already logged stay in History either way.")
                }
                BackupSection()
            }
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onChange(of: bodyweight) {
                if let workout = WorkoutFlow(context: context).active() {
                    workout.bodyweight = bodyweight > 0 ? bodyweight : nil
                    context.commit()
                }
            }
        }
        .presentationDetents([.large])
    }
}
