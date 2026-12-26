import SwiftData
import SwiftUI

/// The exercise's own note, shown every time you do it: seat height, grip, cues.
struct PinnedNote: View {
    let text: String
    var body: some View {
        CueRow(icon: "pin.fill", text: text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Pinned note: \(text)")
    }
}

struct PinnedNoteEditor: View {
    let exercise: Exercise
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var loaded = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            TextField("Seat 4, thumbless grip, elbows in", text: $text, axis: .vertical)
                .lineLimit(3...8).focused($focused)
                .padding(Space.edge)
                .background(Color.raised, in: .rect(cornerRadius: Radius.control))
                .padding(Space.edge)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Color.surface)
                .navigationTitle(exercise.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() }.fontWeight(.semibold) }
        }
        .presentationDetents([.height(260), .large])
        .onAppear {
            guard !loaded else { return }
            (text, loaded, focused) = (exercise.notes, true, true)
        }
        // Kept however the sheet is closed.
        .onDisappear {
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard clean != exercise.notes else { return }
            exercise.notes = clean
            context.commit()
        }
    }
}
