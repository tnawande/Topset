import Foundation
import SwiftData

/// The bundled exercise list, copied into the database on first launch.
enum Catalogue {
    struct Item: Decodable {
        let id, name, equipment, category, kind: String
        let primary, secondary, instructions, images: [String]
        let low, high, rest: Int
        let increment: Double
    }

    static func load() throws -> [Item] {
        guard let url = Bundle.main.url(forResource: "exercises", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
    }

    /// Adds exercises that are not in the database yet. Existing ones keep the user's edits.
    @MainActor
    static func seed(_ context: ModelContext) throws {
        let items = try load()
        let existing = try context.fetch(FetchDescriptor<Exercise>())
        let known = Set(existing.map(\.key))
        guard items.contains(where: { !known.contains($0.id) }) else { return }
        for item in items where !known.contains(item.id) {
            let exercise = Exercise(key: item.id, name: item.name)
            exercise.equipment = item.equipment
            exercise.category = item.category
            exercise.instructions = item.instructions
            exercise.imageNames = item.images
            exercise.primaryRaw = item.primary
            exercise.secondaryRaw = item.secondary
            exercise.kindRaw = item.kind
            exercise.low = item.low
            exercise.high = item.high
            exercise.increment = item.increment
            exercise.restSeconds = item.rest
            context.insert(exercise)
        }
        try context.save()
    }
}
