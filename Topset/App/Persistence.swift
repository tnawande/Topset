import Foundation
import Observation
import SwiftData

enum Persistence {
    static let schema = Schema([Exercise.self, WorkoutTemplate.self, TemplateItem.self, Workout.self, WorkoutEntry.self, SetEntry.self])

    static func container(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let configuration = if let url {
            ModelConfiguration(schema: schema, url: url)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        }
        return try ModelContainer(for: schema, configurations: configuration)
    }
}

/// Reports failed saves, so a full disk never loses sets silently.
@MainActor @Observable
final class SaveMonitor {
    static let shared = SaveMonitor()
    var failure: String?
}

extension ModelContext {
    /// Writes to disk now. Called after every logged set, not left to autosave.
    @MainActor func commit() {
        do { try save() } catch { SaveMonitor.shared.failure = error.localizedDescription }
    }
}
