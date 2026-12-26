import SwiftData
import SwiftUI

struct TemplateListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.order) private var templates: [WorkoutTemplate]
    @State private var deleting: WorkoutTemplate?

    var body: some View {
        List {
            ForEach(templates, id: \.uuid) { template in
                NavigationLink { TemplateEditor(template: template) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(template.name).font(.cardTitle).foregroundStyle(Color.ink)
                        Text(template.isRest ? "Rest day" : "\(template.items.count) exercises")
                            .font(.label).foregroundStyle(Color.dim)
                    }
                    .frame(minHeight: 48)
                }
            }
            .onMove { from, to in
                var list = templates
                list.move(fromOffsets: from, toOffset: to)
                for (index, template) in list.enumerated() { template.order = index }
                context.commit()
            }
            .onDelete { deleting = $0.first.map { templates[$0] } }
            .listRowBackground(Color.surface)
            Button("Add a day", systemImage: "plus") {
                context.insert(WorkoutTemplate(name: "New day", order: templates.count))
                context.commit()
            }
            .frame(minHeight: 44)
            .listRowBackground(Color.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .navigationTitle("Your days")
        .toolbar { EditButton() }
        .warns(when: deleting != nil)
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete day", role: .destructive) {
                if let deleting { context.delete(deleting); context.commit() }
                deleting = nil
            }
        } message: { Text("Past workouts are kept.") }
    }
}

struct TemplateEditor: View {
    @Bindable var template: WorkoutTemplate
    @Environment(\.modelContext) private var context
    @State private var picking = false

    var body: some View {
        List {
            Section {
                TextField("Name", text: $template.name).font(.cardTitle).frame(minHeight: 44)
                Toggle("Rest day", isOn: $template.isRest).tint(Color.plate)
            }
            .listRowBackground(Color.surface)
            if !template.isRest {
                Section {
                    ForEach(template.sortedItems, id: \.persistentModelID) { item in
                        TemplateItemRow(item: item, name: context.exercise(item.exerciseKey)?.name ?? "Removed exercise")
                    }
                    .onMove { from, to in
                        var items = template.sortedItems
                        items.move(fromOffsets: from, toOffset: to)
                        renumber(items)
                    }
                    .onDelete { offsets in
                        var items = template.sortedItems
                        let removed = offsets.map { items[$0] }
                        items.remove(atOffsets: offsets)
                        template.items.removeAll { item in removed.contains { $0 === item } }
                        removed.forEach(context.delete)
                        renumber(items)
                    }
                    Button("Add exercise", systemImage: "plus") { picking = true }.frame(minHeight: 44)
                } footer: { Text("Rep range and increment belong to each exercise. Change them on its page in Exercises.") }
                .listRowBackground(Color.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.ground)
        .navigationTitle(template.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .onChange(of: template.name) { context.commit() }
        .onChange(of: template.isRest) { context.commit() }
        .sheet(isPresented: $picking) {
            ExercisePicker { key in
                let item = TemplateItem(exerciseKey: key, sets: 3, order: template.items.count)
                context.insert(item)
                item.template = template
                context.commit()
            }
        }
    }

    private func renumber(_ items: [TemplateItem]) {
        for (index, item) in items.enumerated() { item.order = index }
        context.commit()
    }
}

private struct TemplateItemRow: View {
    @Bindable var item: TemplateItem
    let name: String
    @Environment(\.modelContext) private var context
    var body: some View {
        Stepper(value: $item.sets, in: 1...12) {
            HStack(spacing: 12) {
                Text("\(item.sets)").font(.numeral(24)).foregroundStyle(Color.plateText).frame(width: 24)
                Text(name).foregroundStyle(Color.ink).lineLimit(2)
            }
        }
        .frame(minHeight: 48)
        .accessibilityLabel("\(name), \(item.sets) \(item.sets == 1 ? "set" : "sets")")
        .onChange(of: item.sets) { context.commit() }
    }
}

/// The exercise list in a sheet. Closes itself once you pick.
struct ExercisePicker: View {
    var title = "Add exercise"
    /// Starts filtered to this muscle, for quick swaps.
    var muscle: Muscle?
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ExerciseListView(title: title, muscle: muscle) { key in
                onPick(key)
                dismiss()
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}
