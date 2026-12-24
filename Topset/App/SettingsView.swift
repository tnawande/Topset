import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("bodyweight") private var bodyweight = 0.0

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
