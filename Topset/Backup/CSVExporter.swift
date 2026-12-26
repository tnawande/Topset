import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Saves every finished set as a spreadsheet file. It can't be restored from: that's what a backup is for.
private struct CSVExporter: ViewModifier {
    @Environment(\.modelContext) private var context
    @Binding var isPresented: Bool
    @State private var document: CSVDocument?
    @State private var exporting = false
    @State private var failure: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) {
                guard isPresented else { return }
                document = CSVDocument(text: ProgressStore(context: context).csv())
                exporting = true
                isPresented = false
            }
            .fileExporter(isPresented: $exporting, document: document, contentType: .commaSeparatedText,
                          defaultFilename: "topset-sets-\(Days.stamp(.now))") { result in
                if case .failure(let error) = result { failure = error.localizedDescription }
            }
            .alert("Export failed", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(failure ?? "") }
    }
}

extension View {
    /// Turns itself off again once the file picker has been asked for.
    func exportsCSV(when isPresented: Binding<Bool>) -> some View { modifier(CSVExporter(isPresented: isPresented)) }
}

struct CSVDocument: FileDocument {
    static let readableContentTypes = [UTType.commaSeparatedText]
    let text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }
    /// The mark at the start tells Excel the file is UTF-8. Without it, accents and symbols come out wrong.
    var data: Data { Data([0xEF, 0xBB, 0xBF]) + Data(text.utf8) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
