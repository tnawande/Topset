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
                Group {
                    Section {
                        HStack {
                            Text("Bodyweight")
                            Spacer()
                            NumberField(value: $bodyweight, label: "Bodyweight in pounds")
                                .multilineTextAlignment(.trailing).numeral(.small).frame(width: 90)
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
                                    Text(Format.number(size)).numeral(.small)
                                }
                                .buttonStyle(.tile(isOn: isOn))
                                .accessibilityLabel("\(Format.number(size)) pound plates")
                                .accessibilityAddTraits(isOn ? .isSelected : [])
                            }
                        }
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
                .listRowBackground(Color.surface)
            }
            .onGround()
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
