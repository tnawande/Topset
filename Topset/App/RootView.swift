import SwiftData
import SwiftUI

struct RootView: View {
    private enum Place { case today, history, progress, exercises }
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var active: [Workout]
    @Environment(\.scenePhase) private var phase
    @State private var rest = RestTimer.shared
    @State private var saves = SaveMonitor.shared
    @State private var showingWorkout = false
    @State private var ending: LiveWorkoutView.Ending?
    @State private var place = Place.today
    @State private var historyPath: [UUID] = []
    @State private var saved: Workout?

    var body: some View {
        TabView(selection: $place) {
            Tab("Today", systemImage: "figure.strengthtraining.traditional", value: .today) {
                NavigationStack { TodayView(isWorkoutOpen: showingWorkout) { showingWorkout = true } }
            }
            Tab("History", systemImage: "calendar", value: .history) { HistoryView(path: $historyPath) }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: .progress) { ProgressTab() }
            Tab("Exercises", systemImage: "list.bullet", value: .exercises) {
                NavigationStack { ExerciseListView() }
            }
        }
        // An unfinished workout opens straight back up after the app was closed.
        .onAppear {
            showingWorkout = !active.isEmpty
            if active.isEmpty { rest.skip() }
        }
        .onChange(of: phase, initial: true) {
            guard phase == .active else { return }
            DayClock.shared.refresh()
            rest.refresh()
            RestNotifications.clearDelivered()
        }
        .fullScreenCover(isPresented: $showingWorkout, onDismiss: finishEnding) {
            if let workout = active.first {
                LiveWorkoutView(workout: workout) { ending = $0; showingWorkout = false }
            }
        }
        .sheet(item: $saved) { workout in
            WorkoutSavedSheet(workout: workout) {
                saved = nil
                historyPath = [workout.uuid]
                place = .history
            }
        }
        .alert("Couldn't save", isPresented: Binding(get: { saves.failure != nil }, set: { if !$0 { saves.failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your last change may not be stored. Check that your iPhone has free space. \(saves.failure ?? "")")
        }
        // Last, so the sheets and the workout get them too.
        .tint(Color.plate)
        // Beyond this, a set no longer fits across the screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    /// Runs once the screen is gone, so nothing on it reads sets that are being deleted.
    private func finishEnding() {
        guard let ending, let workout = active.first else { return }
        self.ending = nil
        let flow = WorkoutFlow(context: context)
        switch ending {
        case .finish(let updateTemplate):
            rest.skip()
            flow.finish(workout, updateTemplate: updateTemplate)
            saved = workout
        case .discard:
            rest.skip()
            flow.discard(workout)
        case .minimise: break
        }
    }
}
