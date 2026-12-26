import SwiftData
import SwiftUI

struct LiveWorkoutView: View {
    enum Ending: Equatable { case minimise, discard, finish(updateTemplate: Bool) }
    private enum Sheet: Identifiable {
        case editSet(SetEntry), addExercise, swap(WorkoutEntry), reorder, finish, settings(Exercise, WorkoutEntry), howTo(String), note(Exercise), plates(Exercise)
        var id: String {
            switch self {
            case .editSet(let set): "set-\(set.uuid)"
            case .addExercise: "add"
            case .swap(let entry): "swap-\(entry.uuid)"
            case .reorder: "reorder"
            case .finish: "finish"
            case .settings(let exercise, _): "settings-\(exercise.key)"
            case .howTo(let key): "how-\(key)"
            case .note(let exercise): "note-\(exercise.key)"
            case .plates(let exercise): "plates-\(exercise.key)"
            }
        }
    }

    let workout: Workout
    let close: (Ending) -> Void
    @Environment(\.modelContext) private var context
    @State private var focus: UUID?
    @State private var sheet: Sheet?
    @State private var removing: WorkoutEntry?
    @State private var logged = 0
    @State private var changed = 0
    @State private var finishedExercises = 0

    private let rest = RestTimer.shared

    private var flow: WorkoutFlow { WorkoutFlow(context: context) }
    private var entries: [WorkoutEntry] { workout.sortedEntries }
    private var current: WorkoutEntry? { entries.first { $0.uuid == focus } ?? resumePoint }

    /// Where you left off: the unfinished exercise you logged last, or the first unfinished one.
    private var resumePoint: WorkoutEntry? {
        let open = entries.filter { !$0.isComplete }
        func lastLog(_ entry: WorkoutEntry) -> Date { entry.sets.compactMap(\.completedAt).max() ?? .distantPast }
        let latest = open.max { lastLog($0) < lastLog($1) }
        return latest.flatMap { lastLog($0) > .distantPast ? $0 : nil } ?? open.first ?? entries.last
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: Space.small) {
                        ForEach(entries, id: \.uuid) { entry in
                            EntryCard(entry: entry, isOpen: entry === current, actions: actions(for: entry))
                                .id(entry.uuid)
                        }
                        if entries.isEmpty {
                            EmptyState(title: "Nothing on the bar yet", message: "Add what you're lifting, and Topset sets your targets from last time.") {
                                Button("Add exercise", systemImage: "plus") { sheet = .addExercise }.buttonStyle(.plate)
                            }
                            .padding(.top, 60)
                        } else {
                            AdaptiveStack {
                                Button("Add exercise", systemImage: "plus") { sheet = .addExercise }
                                if entries.count > 1 { Button("Reorder", systemImage: "arrow.up.arrow.down") { sheet = .reorder } }
                            }
                            .buttonStyle(.quiet)
                            .padding(.top, Space.small)
                        }
                    }
                    .padding(Space.medium)
                    .padding(.bottom, Space.small)
                }
                .onChange(of: focus) {
                    guard let focus else { return }
                    withAnimation(.app) { proxy.scrollTo(focus, anchor: .top) }
                }
            }
            .background(Color.ground)
            .safeAreaInset(edge: .bottom) { logBar }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Hide workout", systemImage: "chevron.down") { close(.minimise) }
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(workout.name).font(.strong).foregroundStyle(Color.ink).lineLimit(1)
                        Text(workout.startedAt, style: .timer).font(.label).monospacedDigit().foregroundStyle(Color.dim)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Finish") { sheet = .finish }.fontWeight(.semibold)
                }
            }
        }
        .sheet(item: $sheet, content: sheetContent)
        .confirmationDialog("Remove \(removing?.exerciseName ?? "")?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove exercise and its sets", role: .destructive) {
                if let removing { remove(removing) }
                removing = nil
            }
        }
        .task { await RestNotifications.requestPermission() }
        .onChange(of: nextUp) { _, next in
            if let next { rest.updateNext(exercise: next.exercise, detail: next.detail) }
        }
        // One buzz per action: a thump for a set, a double tap when it finished the exercise.
        .sensoryFeedback(.impact(weight: .heavy), trigger: logged)
        .sensoryFeedback(.success, trigger: finishedExercises)
        .sensoryFeedback(.selection, trigger: changed)
        .warns(when: removing != nil)
    }

    // MARK: Log bar

    private struct NextUp: Equatable { let exercise, detail: String }

    /// The set you're resting for, as shown in the alert and on the Lock Screen.
    private var nextUp: NextUp? {
        guard let entry = current.flatMap({ $0.isComplete ? nil : $0 }) ?? entries.first(where: { !$0.isComplete }),
              let set = entry.nextSet else { return nil }
        let load = entry.missing(in: set) != nil ? nil : Format.set(weight: set.weight, amount: set.amount, kind: entry.kind)
        return NextUp(exercise: entry.exerciseName, detail: [place(of: set, in: entry), load].compactMap(\.self).joined(separator: ", "))
    }

    private var logBar: some View {
        VStack(spacing: 0) {
            RestBar(timer: rest) { rest.skip(); changed += 1 }
            if let entry = current, let set = entry.nextSet {
                let missing = entry.missing(in: set)
                Button {
                    missing != nil ? (sheet = .editSet(set)) : log(set, in: entry)
                } label: {
                    VStack(spacing: 0) {
                        Text(missing.map { "Enter \($0)" } ?? "Log \(Format.set(weight: set.weight, amount: set.amount, kind: entry.kind))").numeral(.medium)
                            .contentTransition(.numericText())
                        Text(position(of: set, in: entry)).font(.label).opacity(0.8)
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                }
                .buttonStyle(.plate)
            } else if let next = entries.first(where: { !$0.isComplete }) {
                Button("Next: \(next.exerciseName)") { focus = next.uuid }.buttonStyle(.plate).lineLimit(2)
            } else if !entries.isEmpty {
                Button("Finish workout") { sheet = .finish }.buttonStyle(.plate)
            }
        }
        .padding(.horizontal, Space.medium)
        .padding(.vertical, Space.small)
        .background {
            // Fades the cards out instead of cutting them off.
            Color.ground.ignoresSafeArea().overlay(alignment: .top) {
                LinearGradient(colors: [Color.ground.opacity(0), Color.ground], startPoint: .top, endPoint: .bottom)
                    .frame(height: 24).offset(y: -24).allowsHitTesting(false)
            }
        }
    }

    static func describe(_ set: SetEntry, _ kind: ExerciseKind) -> String {
        (set.type == .drop ? "drop " : "") + Format.set(weight: set.weight, amount: set.amount, kind: kind)
    }

    private func position(of set: SetEntry, in entry: WorkoutEntry) -> String {
        "\(place(of: set, in: entry)) · \(entry.exerciseName)"
    }

    private func place(of set: SetEntry, in entry: WorkoutEntry) -> String {
        guard set.type.countsTowardTarget else { return set.type.label }
        let straight = entry.targetSets
        let number = "Set \((straight.firstIndex { $0 === set } ?? 0) + 1) of \(straight.count)"
        return number + (set.type == .failure ? ", to failure" : "")
    }

    // MARK: Actions

    private func log(_ set: SetEntry, in entry: WorkoutEntry) {
        focus = entry.uuid
        withAnimation(.app) { flow.log(set) }
        if entry.isComplete { finishedExercises += 1 } else { logged += 1 }
        // Exercise done: move on to the next unfinished one, searching downwards first.
        if entry.isComplete {
            let list = entries
            let index = list.firstIndex { $0 === entry } ?? 0
            let next = list[(index + 1)...].first { !$0.isComplete } ?? list.first { !$0.isComplete }
            if let next { withAnimation(.app) { focus = next.uuid } }
        }
        // Nothing left to rest for after the last set.
        if let next = nextUp {
            rest.start(after: set.uuid, seconds: context.exercise(entry.exerciseKey)?.restSeconds ?? 120,
                       exercise: next.exercise, detail: next.detail)
        } else {
            rest.skip()
        }
    }

    private func remove(_ entry: WorkoutEntry) {
        if focus == entry.uuid { focus = nil }
        entry.sets.forEach { rest.cancel(startedBy: $0.uuid) }
        withAnimation(.app) { flow.remove(entry) }
        changed += 1
    }

    private func actions(for entry: WorkoutEntry) -> EntryCard.Actions {
        .init(
            open: { withAnimation(.app) { focus = entry.uuid }; changed += 1 },
            toggle: { set in
                if set.isDone {
                    flow.unlog(set); rest.cancel(startedBy: set.uuid); changed += 1
                } else if entry.missing(in: set) != nil {
                    sheet = .editSet(set)
                } else {
                    log(set, in: entry)
                }
            },
            edit: { sheet = .editSet($0) },
            effort: { flow.setRepsLeft($0, $1); changed += 1 },
            deleteSet: { set in rest.cancel(startedBy: set.uuid); withAnimation(.app) { flow.remove(set) }; changed += 1 },
            setType: { set, type in withAnimation(.app) { flow.setType(set, type) }; changed += 1 },
            addSet: { type in withAnimation(.app) { flow.addSet(to: entry, type: type) }; changed += 1 },
            note: { if let exercise = context.exercise(entry.exerciseKey) { sheet = .note(exercise) } },
            swap: { sheet = .swap(entry) },
            settings: { if let exercise = context.exercise(entry.exerciseKey) { sheet = .settings(exercise, entry) } },
            plates: { if let exercise = context.exercise(entry.exerciseKey) { sheet = .plates(exercise) } },
            rest: { seconds in
                context.exercise(entry.exerciseKey)?.restSeconds = seconds
                context.commit()
                changed += 1
            },
            howTo: { sheet = .howTo(entry.exerciseKey) },
            remove: { entry.sets.contains(where: \.isDone) ? (removing = entry) : remove(entry) },
            deload: { flow.deload(entry); changed += 1 },
            newRange: { flow.takeNewRange(entry); changed += 1 })
    }

    @ViewBuilder private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .editSet(let set):
            if let entry = set.entry {
                SetEditor(set: set, entry: entry, exercise: context.exercise(entry.exerciseKey)) { log(set, in: entry) }
            }
        case .addExercise:
            ExercisePicker { key in
                guard let exercise = context.exercise(key) else { return }
                focus = flow.add(exercise, to: workout).uuid
            }
        case .swap(let entry):
            ExercisePicker(title: "Swap exercise", muscle: context.exercise(entry.exerciseKey)?.primary.first) { key in
                guard let exercise = context.exercise(key), key != entry.exerciseKey else { return }
                focus = flow.swap(entry, for: exercise).uuid
            }
        case .reorder: ReorderSheet(workout: workout)
        case .finish: FinishSheet(workout: workout, close: close)
        case .settings(let exercise, let entry): ExerciseEditor(exercise: exercise) { _ in flow.replan(entry) }
        case .plates(let exercise): StartingWeightEditor(exercise: exercise)
        case .note(let exercise): PinnedNoteEditor(exercise: exercise)
        case .howTo(let key): NavigationStack { ExerciseDetailView(key: key) }
        }
    }
}

private struct ReorderSheet: View {
    let workout: Workout
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                ForEach(workout.sortedEntries, id: \.uuid) { entry in
                    HStack {
                        Text(entry.exerciseName).foregroundStyle(Color.ink)
                        Spacer()
                        PlateProgress(entry: entry)
                    }
                    .frame(minHeight: 48)
                    .listRowBackground(Color.surface)
                }
                .onMove { WorkoutFlow(context: context).move(workout, from: $0, to: $1) }
            }
            .environment(\.editMode, .constant(.active))
            .onGround()
            .navigationTitle("Drag to reorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}
