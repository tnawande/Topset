import SwiftData
import SwiftUI

/// The exercise's own note, shown every time you do it: seat height, grip, cues.
struct PinnedNote: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "pin.fill").font(.system(size: 13)).foregroundStyle(Color.plateText)
            Text(text).font(.system(size: 16, weight: .medium)).foregroundStyle(Color.ink)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .background(Color.raised, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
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
                .font(.system(size: 19)).lineLimit(3...8).focused($focused)
                .padding(14)
                .background(Color.raised, in: .rect(cornerRadius: 14))
                .padding(16)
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
