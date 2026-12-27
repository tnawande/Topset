import SwiftData
import SwiftUI

/// Search, filters and results. Used by the Exercises tab and, with `onPick`, as the exercise picker.
struct ExerciseListView: View {
    var onPick: ((String) -> Void)?
    private let title: String

    @Environment(ExerciseLibrary.self) private var library
    @Environment(\.modelContext) private var context
    @State private var filter: ExerciseSearch.Filter
    @State private var creating = false

    init(title: String = "Exercises", muscle: Muscle? = nil, onPick: ((String) -> Void)? = nil) {
        self.title = title
        self.onPick = onPick
        _filter = State(initialValue: .init(muscle: muscle))
    }

    var body: some View {
        let results = ExerciseSearch.run(filter, in: library.items)
        List {
            Section {
                ForEach(results) { item in
                    row(item)
                        .listRowBackground(Color.ground)
                        .listRowSeparatorTint(Color.hairline)
                        .swipeActions(edge: .trailing) {
                            Button(item.isFavourite ? "Unfavourite" : "Favourite",
                                   systemImage: item.isFavourite ? "star.slash" : "star") { toggleFavourite(item) }
                                .tint(Color.raised)
                        }
                }
            } header: {
                filters(count: results.count)
                    .textCase(nil)
                    .listRowInsets(EdgeInsets())
            }
        }
        .listStyle(.plain)
        .onGround()
        .overlay {
            if results.isEmpty {
                EmptyState(title: "No match", message: "Clear a filter, or add it as your own exercise.") {
                    Button("Create exercise") { creating = true }.buttonStyle(.plate)
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(onPick == nil ? .large : .inline)
        .searchable(text: $filter.query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Name, muscle or equipment")
        .autocorrectionDisabled()
        .toolbar {
            Button("New exercise", systemImage: "plus") { creating = true }
        }
        .navigationDestination(for: String.self) { ExerciseDetailView(key: $0) }
        .sheet(isPresented: $creating) {
            ExerciseEditor(exercise: nil, suggestedName: filter.query) { onPick?($0) }
        }
        .sensoryFeedback(.selection, trigger: filter.muscle)
        .sensoryFeedback(.selection, trigger: filter.equipment)
        .sensoryFeedback(.selection, trigger: filter.favouritesOnly)
    }

    @ViewBuilder private func row(_ item: ExerciseSummary) -> some View {
        if let onPick {
            Button { onPick(item.id) } label: { ExerciseRow(item: item) }.buttonStyle(.plain)
        } else {
            NavigationLink(value: item.id) { ExerciseRow(item: item) }
        }
    }

    private func filters(count: Int) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.small) {
                Button { filter.favouritesOnly.toggle() } label: {
                    FilterKey(text: "Favourites", isOn: filter.favouritesOnly)
                }
                .accessibilityAddTraits(filter.favouritesOnly ? .isSelected : [])
                Menu {
                    Picker("Muscle", selection: $filter.muscle) {
                        Text("Any muscle").tag(Muscle?.none)
                        ForEach(Muscle.allCases) { Text($0.label).tag(Muscle?.some($0)) }
                    }
                } label: { FilterKey(text: filter.muscle?.label ?? "Muscle", isOn: filter.muscle != nil, opensMenu: true) }
                Menu {
                    Picker("Equipment", selection: $filter.equipment) {
                        Text("Any equipment").tag(String?.none)
                        ForEach(library.equipment, id: \.self) { Text($0.equipmentLabel).tag(String?.some($0)) }
                    }
                } label: { FilterKey(text: filter.equipment?.equipmentLabel ?? "Equipment", isOn: filter.equipment != nil, opensMenu: true) }
                if filter.isActive {
                    Button("Clear") { filter = .init(query: filter.query) }
                        .buttonStyle(.text).padding(.horizontal, Space.tight)
                }
                Text("\(count)").font(.label).foregroundStyle(Color.dim).monospacedDigit()
                    .accessibilityLabel("\(count) exercises")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Space.edge)
            .padding(.vertical, Space.small)
        }
        .scrollIndicators(.hidden)
        .background(Color.ground)
    }

    private func toggleFavourite(_ item: ExerciseSummary) {
        guard let exercise = context.exercise(item.id) else { return }
        exercise.isFavourite.toggle()
        context.commit()
        library.reload(context)
    }
}

struct ExerciseRow: View {
    let item: ExerciseSummary
    var body: some View {
        HStack(spacing: Space.medium) {
            ExercisePhoto(name: item.image, exercise: item.name)
                .frame(width: 60, height: 60)
                .clipShape(.rect(cornerRadius: Radius.control))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.strong).foregroundStyle(Color.ink).lineLimit(3)
                Text("\(item.primary.map(\.label).joined(separator: ", ")) · \(item.isCustom ? "Yours" : item.equipment.equipmentLabel)")
                    .font(.label).foregroundStyle(Color.dim).lineLimit(2)
            }
            Spacer(minLength: 0)
            if item.isFavourite {
                Image(systemName: "star.fill").font(.footnote).foregroundStyle(Color.plate)
                    .accessibilityLabel("Favourite")
            }
        }
        .frame(minHeight: 68)
        .contentShape(.rect)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 60 + Space.medium }  // Under the name, not the initials.
    }
}

private struct FilterKey: View {
    let text: String
    let isOn: Bool
    var opensMenu = false
    var body: some View {
        HStack(spacing: 6) {
            Text(text)
            if opensMenu { Image(systemName: "chevron.down").font(.caption2.weight(.bold)) }
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .foregroundStyle(isOn ? Color.onPlate : Color.ink)
        .padding(.horizontal, Space.medium)
        .frame(minHeight: 44)
        .background(isOn ? Color.plate : Color.raised, in: .rect(cornerRadius: Radius.control))
        .contentShape(.rect)
    }
}

extension String {
    /// The dataset says "body only"; lifters say bodyweight.
    var equipmentLabel: String { self == "body only" ? "Bodyweight" : capitalized }
}
