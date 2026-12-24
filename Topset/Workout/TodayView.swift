import SwiftData
import SwiftUI

struct TodayView: View {
    let openWorkout: () -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }) private var active: [Workout]
    @AppStorage("bodyweight") private var bodyweight = 0.0
    @State private var chosen: UUID?
    @State private var restLogged = 0
    @State private var settings = false

    private var selected: WorkoutTemplate? { templates.first { $0.uuid == chosen } ?? upNext }

    /// The day after the one you did last, wrapping round.
    private var upNext: WorkoutTemplate? {
        guard let last = templates.filter({ $0.lastUsed != nil }).max(by: { $0.lastUsed! < $1.lastUsed! }),
              let index = templates.firstIndex(where: { $0 === last }) else { return templates.first }
        return templates[(index + 1) % templates.count]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let workout = active.first { resume(workout) } else if let selected { hero(selected) }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Your days").font(.title2).foregroundStyle(Color.ink)
                        Spacer()
                        NavigationLink("Edit") { TemplateListView() }
                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.plateText)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    ForEach(templates, id: \.uuid) { dayRow($0) }
                }
                if active.isEmpty {
                    Button("Start an empty workout") {
                        WorkoutFlow(context: context).start(nil, bodyweight: bodyweight > 0 ? bodyweight : nil)
                        openWorkout()
                    }
                    .buttonStyle(QuietButtonStyle())
                }
            }
            .padding(16)
        }
        .background(Color.ground)
        .navigationTitle(Date.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
        .toolbar { Button("Settings", systemImage: "gearshape") { settings = true } }
        .sheet(isPresented: $settings) { SettingsView() }
        .sensoryFeedback(.success, trigger: restLogged)
        .sensoryFeedback(.selection, trigger: chosen)
    }

    private func hero(_ template: WorkoutTemplate) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(template.name)
                .font(.numeral(58)).foregroundStyle(Color.ink)
                .lineLimit(1).minimumScaleFactor(0.5)
            if template.isRest {
                Text("Nothing to lift. Log it so tomorrow's day lines up.").foregroundStyle(Color.dim)
                Button("Log rest day") {
                    WorkoutFlow(context: context).logRestDay(template)
                    chosen = nil
                    restLogged += 1
                }
                .buttonStyle(PlateButtonStyle())
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(template.sortedItems, id: \.persistentModelID) { item in
                        if let exercise = context.exercise(item.exerciseKey) {
                            HStack(spacing: 10) {
                                Text("\(item.sets)").font(.numeral(20)).foregroundStyle(Color.dim).frame(width: 16)
                                Text(exercise.name).font(.system(size: 16)).foregroundStyle(Color.ink).lineLimit(1)
                            }
                        }
                    }
                }
                Button("Start workout") {
                    WorkoutFlow(context: context).start(template, bodyweight: bodyweight > 0 ? bodyweight : nil)
                    chosen = nil
                    openWorkout()
                }
                .buttonStyle(PlateButtonStyle())
            }
        }
    }

    private func resume(_ workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(workout.name).font(.numeral(58)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.5)
            HStack(spacing: 6) {
                Text("Started")
                Text(workout.startedAt, style: .relative)
                Text("ago")
            }
            .foregroundStyle(Color.dim)
            Button("Resume workout", action: openWorkout).buttonStyle(PlateButtonStyle())
        }
    }

    private func dayRow(_ template: WorkoutTemplate) -> some View {
        let isSelected = active.isEmpty && template === selected
        return Button { chosen = template.uuid } label: {
            HStack(spacing: 14) {
                Capsule().fill(isSelected ? Color.plate : Color.raised).frame(width: 8, height: 34)
                Text(template.name).font(.cardTitle).foregroundStyle(Color.ink)
                Spacer()
                Text(template.lastUsed.map { Self.ago($0) } ?? "Not done yet").font(.label).foregroundStyle(Color.dim)
            }
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!active.isEmpty)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .overlay(alignment: .bottom) { Rectangle().fill(Color.hairline).frame(height: 0.5) }
    }

    private static func ago(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: date),
                                                   to: Calendar.current.startOfDay(for: .now)).day ?? 0
        return days <= 0 ? "Today" : days == 1 ? "Yesterday" : "\(days) days ago"
    }
}
