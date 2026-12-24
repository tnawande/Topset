import Foundation

/// Muscles used for filters and weekly set counts. Raw values match `exercises.json`.
enum Muscle: String, CaseIterable, Codable, Identifiable, Sendable {
    case chest
    case frontDelts, sideDelts, rearDelts
    case lats, middleBack, lowerBack, traps
    case biceps, triceps, forearms
    case quadriceps, hamstrings, glutes, calves, adductors, abductors
    case abdominals, neck

    var id: String { rawValue }

    var label: String {
        switch self {
        case .chest: "Chest"
        case .frontDelts: "Front delts"
        case .sideDelts: "Side delts"
        case .rearDelts: "Rear delts"
        case .lats: "Lats"
        case .middleBack: "Mid back"
        case .lowerBack: "Lower back"
        case .traps: "Traps"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .quadriceps: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .calves: "Calves"
        case .adductors: "Adductors"
        case .abductors: "Abductors"
        case .abdominals: "Abs"
        case .neck: "Neck"
        }
    }
}
