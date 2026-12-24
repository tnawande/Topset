import Foundation
import SwiftData

@Model
final class WorkoutTemplate {
    var uuid: UUID = UUID()
    var name: String = ""
    var order: Int = 0
    var isRest: Bool = false
    var lastUsed: Date?
    @Relationship(deleteRule: .cascade, inverse: \TemplateItem.template) var items: [TemplateItem] = []

    init(name: String, order: Int, isRest: Bool = false) {
        self.name = name
        self.order = order
        self.isRest = isRest
    }

    var sortedItems: [TemplateItem] { items.sorted { $0.order < $1.order } }
}

@Model
final class TemplateItem {
    var order: Int = 0
    var exerciseKey: String = ""
    var sets: Int = 3
    var template: WorkoutTemplate?

    init(exerciseKey: String, sets: Int, order: Int) {
        self.exerciseKey = exerciseKey
        self.sets = sets
        self.order = order
    }
}
