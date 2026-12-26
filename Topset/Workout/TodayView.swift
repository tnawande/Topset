import SwiftData
import SwiftUI

struct TodayView: View {
    let isWorkoutOpen: Bool
    let openWorkout: () -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }) private var active: [Workout]
    @AppStorage("bodyweight") private var bodyweight = 0.0
    @State private var chosen: UUID?
    /// The workout just started here. Today keeps its look until that closes, so nothing changes behind it as it slides up.
    @State private var opening: UUID?
    @State private var restLogged = 0
    @State private var started = 0
    @State private var settings = false
    private let clock = DayClock.shared

    private var inProgress: Workout? { active.first { $0.uuid != opening } }
    private var selected: WorkoutTemplate? { templates.first { $0.uuid == chosen } ?? upNext }

    /// The day after the one you did last, wrapping round.
    private var upNext: WorkoutTemplate? {
        guard let last = templates.filter({ $0.lastUsed != nil }).max(by: { $0.lastUsed! < $1.lastUsed! }),
              let index = templates.firstIndex(where: { $0 === last }) else { return templates.first }
        return templates[(index + 1) % templates.count]
    }

    var body: some View {
        ScrollView {
            AlertWarning(gap: Space.edge)
            VStack(alignment: .leading, spacing: Space.section) {
                if let inProgress { resume(inProgress) } else if let selected { hero(selected) }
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
        .sensoryFeedback(.success, trigger: restLogged)
        .sensoryFeedback(.selection, trigger: chosen) { _, new in new != nil }
        .sensoryFeedback(.impact(weight: .medium), trigger: started)
    }

    private func start(_ template: WorkoutTemplate?) {
        opening = WorkoutFlow(context: context).start(template, bodyweight: bodyweight > 0 ? bodyweight : nil).uuid
        started += 1
        openWorkout()
    }

    private func hero(_ template: WorkoutTemplate) -> some View {
        VStack(alignment: .leading, spacing: Space.edge) {
            heroName(template.name)
            if template.isRest {
                Text("Nothing to lift. Log it so tomorrow's day lines up.").foregroundStyle(Color.dim)
                Button("Log rest day") {
                    WorkoutFlow(context: context).logRestDay(template)
                    chosen = nil
                    restLogged += 1
                }
                .buttonStyle(.plate)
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
        return Button { chosen = template.uuid } label: {
            HStack(spacing: Space.medium) {
                Plate(isLoaded: isSelected)
                Text(template.name).font(.name).foregroundStyle(Color.ink).multilineTextAlignment(.leading)
                Spacer(minLength: Space.small)
                if let day = template.lastUsed { Text(Days.ago(day, now: clock.now)).font(.label).foregroundStyle(Color.dim) }
            }
            .ruledRow()
        }
        .buttonStyle(.plain)
        .disabled(inProgress != nil)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
