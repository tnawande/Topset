import Foundation
import Observation
import SwiftData

/// A light copy of an exercise, so search never touches the database while you type.
struct ExerciseSummary: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let equipment: String
    let primary: [Muscle]
    let secondary: [Muscle]
    let image: String?
    let isFavourite: Bool
    let isCustom: Bool
    /// Stretches and cardio rank below lifts.
    let isLift: Bool
    /// Name, equipment and muscles in lowercase with punctuation removed.
    let words: String
    /// Name with no spaces, so "pull up" finds "Pullups".
    let squashed: String

    init(id: String, name: String, equipment: String, primary: [Muscle], secondary: [Muscle] = [],
         image: String? = nil, isFavourite: Bool = false, isCustom: Bool = false, isLift: Bool = true) {
        self.id = id
        self.name = name
        self.equipment = equipment
        self.primary = primary
        self.secondary = secondary
        self.image = image
        self.isFavourite = isFavourite
        self.isCustom = isCustom
        self.isLift = isLift
        let clean = ExerciseSearch.normalise(name)
        words = " " + ([clean, equipment] + primary.map { $0.label.lowercased() }).joined(separator: " ")
        squashed = clean.replacingOccurrences(of: " ", with: "")
    }
}

/// Pure search logic: no database, no UI.
enum ExerciseSearch {
    struct Filter: Equatable {
        var query = ""
        var muscle: Muscle?
        var equipment: String?
        var favouritesOnly = false
        var isActive: Bool { muscle != nil || equipment != nil || favouritesOnly }
    }

    private static let shorthand = [
        "db": "dumbbell", "bb": "barbell", "kb": "kettlebell", "rdl": "romanian deadlift",
        "ohp": "military press", "dl": "deadlift", "tri": "triceps", "tris": "triceps",
        "bis": "biceps", "ext": "extension", "flys": "fly", "flies": "fly",
    ]

    static func normalise(_ text: String) -> String {
        text.lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: " ")
    }

    static func run(_ filter: Filter, in items: [ExerciseSummary]) -> [ExerciseSummary] {
        let typed = normalise(filter.query)
        let tokens = typed.split(separator: " ")
            .flatMap { (shorthand[String($0)] ?? String($0)).split(separator: " ").map(String.init) }
        let squashed = tokens.joined()

        var scored: [(item: ExerciseSummary, score: Int)] = []
        for item in items {
            if filter.favouritesOnly && !item.isFavourite { continue }
            if let equipment = filter.equipment, item.equipment != equipment { continue }
            if let muscle = filter.muscle, !item.primary.contains(muscle) { continue }
            guard !tokens.isEmpty else {
                scored.append((item, item.isFavourite ? 0 : item.isLift ? 1 : 2))
                continue
            }
            let name = item.squashed
            let score: Int
            if name == squashed { score = 0 }
            else if name.hasPrefix(squashed) { score = 1 }
            else if tokens.allSatisfy({ item.words.contains(" " + $0) }) { score = 2 }
            else if name.contains(squashed) { score = 3 }
            else if tokens.allSatisfy({ item.words.contains($0) }) { score = 4 }
            else { continue }
            scored.append((item, score * 3 + (item.isFavourite ? 0 : item.isLift ? 1 : 2)))
        }
        // Items arrive sorted by name. Shorter names first inside a score puts the plain lift on top.
        return scored.enumerated().sorted { a, b in
            if a.element.score != b.element.score { return a.element.score < b.element.score }
            if !tokens.isEmpty, a.element.item.name.count != b.element.item.name.count {
                return a.element.item.name.count < b.element.item.name.count
            }
            return a.offset < b.offset
        }.map(\.element.item)
    }
}

@MainActor @Observable
final class ExerciseLibrary {
    private(set) var items: [ExerciseSummary] = []
    private(set) var equipment: [String] = []

    func reload(_ context: ModelContext) {
        let descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { !$0.isHidden })
        let exercises = (try? context.fetch(descriptor)) ?? []
        items = exercises.map {
            ExerciseSummary(id: $0.key, name: $0.name, equipment: $0.equipment, primary: $0.primary,
                            secondary: $0.secondary, image: $0.imageNames.first,
                            isFavourite: $0.isFavourite, isCustom: $0.isCustom,
                            isLift: !["stretching", "cardio"].contains($0.category))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        equipment = Array(Set(items.map(\.equipment))).sorted()
    }
}

extension ModelContext {
    func exercise(_ key: String) -> Exercise? {
        var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { $0.key == key })
        descriptor.fetchLimit = 1
        return try? fetch(descriptor).first
    }
}
