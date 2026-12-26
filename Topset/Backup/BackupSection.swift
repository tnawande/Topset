import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// "Your data" in Settings: export to Files, restore, undo.
struct BackupSection: View {
    @Environment(\.modelContext) private var context
    @Environment(ExerciseLibrary.self) private var library
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }) private var active: [Workout]
    @AppStorage("bodyweight") private var bodyweight = 0.0
    @AppStorage("lastExport") private var lastExport = 0.0
    @State private var document: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var exportingCSV = false
    @State private var pending: Backup?
    @State private var message: (title: String, detail: String)?
    @State private var canUndo = false

    private var store: BackupStore { BackupStore(context: context) }

    var body: some View {
        Section {
            Button("Export backup", systemImage: "square.and.arrow.up", action: export)
                .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                              defaultFilename: "topset-backup-\(Days.stamp(.now))") { result in
                    switch result {
                    case .success: lastExport = Date.now.timeIntervalSinceReferenceDate
                    case .failure(let error): message = ("Export failed", error.localizedDescription)
                    }
                }
                // On one row, not the section: SwiftUI repeats a section's modifiers on every row.
                .warns(when: pending != nil)
                .alert("Replace everything in Topset?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                       presenting: pending) { backup in
                    Button("Replace", role: .destructive) { restore(backup) }
                    Button("Cancel", role: .cancel) {}
                } message: { backup in
                    Text("Backup from \(backup.exportedAt.formatted(date: .abbreviated, time: .shortened)): "
                        + "\(count(backup.workouts.count, "workout")), \(count(backup.setCount, "set")). You can undo this afterwards.")
                }
                .alert(message?.title ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                    Button("OK", role: .cancel) {}
                } message: { Text(message?.detail ?? "") }
            Button("Restore from a backup", systemImage: "square.and.arrow.down") { importing = true }
                .disabled(!active.isEmpty)
                .fileImporter(isPresented: $importing, allowedContentTypes: [.json], onCompletion: read)
            Button("Export sets as CSV", systemImage: "tablecells") { exportingCSV = true }.exportsCSV(when: $exportingCSV)
            if canUndo {
                Button("Undo last restore", systemImage: "arrow.uturn.backward", action: undo).disabled(!active.isEmpty)
            }
        } header: { Text("Your data") } footer: { Text(footer) }
        .frame(minHeight: 40)
        .onAppear { canUndo = store.undoBackup != nil }
    }

    private var footer: String {
        if !active.isEmpty { return "Finish or discard your current workout before restoring." }
        let last = lastExport == 0 ? "You haven't exported yet."
            : "Last export: \(Date(timeIntervalSinceReferenceDate: lastExport).formatted(date: .abbreviated, time: .shortened))."
        return "\(last) Your data lives only on this iPhone, and deleting the app deletes it. A CSV is for spreadsheets. Only a backup can be restored."
    }

    private func count(_ value: Int, _ noun: String) -> String { "\(value) \(noun)\(value == 1 ? "" : "s")" }

    private func export() {
        do {
            document = BackupDocument(data: try store.snapshot(bodyweight: bodyweight).encoded())
            exporting = true
        } catch { message = ("Export failed", error.localizedDescription) }
    }

    private func read(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            pending = try Backup.decode(Data(contentsOf: url))
        } catch { message = ("Can't restore", error.localizedDescription) }
    }

    private func restore(_ backup: Backup) {
        do {
            try store.restore(backup, currentBodyweight: bodyweight)
            finish(backup, "Restored")
        } catch { message = ("Can't restore", error.localizedDescription) }
    }

    private func undo() {
        do { finish(try store.undoRestore(), "Restore undone") } catch { message = ("Can't undo", error.localizedDescription) }
    }

    private func finish(_ backup: Backup, _ title: String) {
        bodyweight = backup.bodyweightSetting
        library.reload(context)
        canUndo = store.undoBackup != nil
        message = (title, "You have \(count(backup.workouts.count, "workout")) and \(count(backup.setCount, "set")).")
    }
}

struct BackupDocument: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
