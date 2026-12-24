import SwiftData
import SwiftUI

struct RootView: View {
    @State private var saves = SaveMonitor.shared

    var body: some View {
        TabView {
            Tab("Exercises", systemImage: "list.bullet") {
                NavigationStack { ExerciseListView() }
            }
        }
        .tint(Color.plateText)
        .preferredColorScheme(.dark)
        .alert("Couldn't save", isPresented: Binding(get: { saves.failure != nil }, set: { if !$0 { saves.failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your last change may not be stored. Check that your iPhone has free space. \(saves.failure ?? "")")
        }
    }
}
