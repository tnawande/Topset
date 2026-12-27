import SwiftData
import SwiftUI

struct TodayView: View {
    let isWorkoutOpen: Bool
    let openWorkout: () -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }) private var active: [Workout]
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse) private var done: [Workout]
    @AppStorage("bodyweight") private var bodyweight = 0.0
    @State private var chosen: UUID?
    /// What was picked when the rest day was logged, so Undo can bring that back too.
    @State private var chosenBeforeRest: UUID?
    /// The workout just started here. Today keeps its look until that closes, so nothing changes behind it as it slides up.
    @State private var opening: UUID?
    @State private var restLogged = 0
    @State private var started = 0
    @State private var settings = false
    private let clock = DayClock.shared

    private var inProgress: Workout? { active.first { $0.uuid != opening } }
    private var plan: Plan { Plan(days: templates, done: done) }
    private var selected: WorkoutTemplate? { templates.first { $0.uuid == chosen } ?? plan.upNext }

    var body: some View {
        ScrollView {
            AlertWarning(gap: Space.edge)
            VStack(alignment: .leading, spacing: Space.section) {
                if let inProgress { resume(inProgress) } else if let selected {
                    // On the rest day itself this takes the place of the button.
                    if !selected.isRest, plan.today(now: clock.now) == .rested { restLoggedRow }
                    hero(selected)
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        SectionTitle("Your days")
                        NavigationLink("Edit") { TemplateListView() }.buttonStyle(.text).accessibilityLabel("Edit your days")
                    }
                    ForEach(templates, id: \.uuid) { dayRow($0) }
                }
                if inProgress == nil {
                    Button("Start an empty workout") { start(nil) }.buttonStyle(.quiet)
                }
            }
        }
        .contentMargins(Space.edge, for: .scrollContent)
        .background(Color.ground)
        .navigationTitle(clock.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Settings", systemImage: "gearshape") { settings = true } }
        .sheet(isPresented: $settings) { SettingsView() }
        .onChange(of: isWorkoutOpen) { _, isOpen in
            if !isOpen { (opening, chosen) = (nil, nil) }
        }
        .sensoryFeedback(trigger: restLogged) { old, new in new > old ? .success : .selection }
        .sensoryFeedback(.selection, trigger: chosen) { _, new in new != nil }
        .sensoryFeedback(.impact(weight: .medium), trigger: started)
    }

    private func start(_ template: WorkoutTemplate?) {
        opening = WorkoutFlow(context: context).start(template, bodyweight: bodyweight > 0 ? bodyweight : nil).uuid
        started += 1
        openWorkout()
    }

    private func logRest(_ template: WorkoutTemplate) {
        // In case midnight has passed since the screen was drawn.
        clock.refresh()
        withAnimation(.app) {
            guard WorkoutFlow(context: context).logRestDay(template) else { return }
            (chosenBeforeRest, chosen) = (chosen, nil)
            restLogged += 1
        }
    }

    private func undoRest() {
        withAnimation(.app) {
            WorkoutFlow(context: context).undoRestDay(now: clock.now)
            chosen = chosen ?? chosenBeforeRest
            chosenBeforeRest = nil
            restLogged -= 1
        }
    }

    private var restLoggedRow: some View {
        HStack(spacing: Space.medium) {
            Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(Color.plate).accessibilityHidden(true)
            Text("Rest day logged").font(.strong).foregroundStyle(Color.ink)
            Spacer(minLength: 0)
            Button("Undo", action: undoRest).buttonStyle(.text).accessibilityLabel("Undo rest day")
        }
        .padding(.horizontal, Space.edge)
        .frame(minHeight: 58)
        .background(Color.surface, in: .rect(cornerRadius: Radius.control))
    }

    private func hero(_ template: WorkoutTemplate) -> some View {
        VStack(alignment: .leading, spacing: Space.edge) {
            heroName(template.name)
            if template.isRest {
                switch plan.today(now: clock.now) {
                case .open:
                    Text(plan.upNext.flatMap { $0.isRest ? nil : "Nothing to lift. \($0.name) stays up next." }
                        ?? "Nothing to lift. Log it so tomorrow's day lines up.")
                        .foregroundStyle(Color.dim)
                    Button("Log rest day") { logRest(template) }.buttonStyle(.plate)
                case .rested: restLoggedRow
                case .trained: Text("You already trained today.").foregroundStyle(Color.dim)
                }
            } else {
                VStack(alignment: .leading, spacing: Space.small) {
                    ForEach(template.sortedItems, id: \.persistentModelID) { item in
                        if let exercise = context.exercise(item.exerciseKey) {
                            HStack(alignment: .firstTextBaseline, spacing: Space.medium) {
                                Text("\(item.sets)").numeral(.small).foregroundStyle(Color.dim)
                                Text(exercise.name).foregroundStyle(Color.ink)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(exercise.name), \(Format.count(item.sets, "set"))")
                        }
                    }
                }
                Button("Start workout") { start(template) }.buttonStyle(.plate)
            }
        }
    }

    /// The biggest thing on the screen: what you're training.
    private func heroName(_ name: String) -> some View {
        Text(name).numeral(.hero).foregroundStyle(Color.ink).lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
    }

    private func resume(_ workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: Space.edge) {
            heroName(workout.name)
            HStack(spacing: 6) {
                Text("Started")
                Text(workout.startedAt, style: .relative)
                Text("ago")
            }
            .foregroundStyle(Color.dim)
            Button("Resume workout", action: openWorkout).buttonStyle(.plate)
        }
    }

    private func dayRow(_ template: WorkoutTemplate) -> some View {
        let isSelected = inProgress == nil && template === selected
        let status = inProgress == nil ? plan.status(of: template, selected: selected) : nil
        return Button { chosen = template.uuid } label: {
            HStack(spacing: Space.medium) {
                Plate(isLoaded: isSelected)
                AdaptiveStack(spacing: Space.small) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(template.name).font(.name).foregroundStyle(Color.ink).multilineTextAlignment(.leading)
                        if let status { Text(status).font(.label).foregroundStyle(isSelected ? Color.plate : Color.dim) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(Days.last(plan.lastDone(template), now: clock.now)).font(.label).foregroundStyle(Color.dim).fixedSize()
                }
            }
            .ruledRow(minHeight: 68)
        }
        .buttonStyle(.plain)
        .disabled(inProgress != nil)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
