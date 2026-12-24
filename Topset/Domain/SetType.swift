import Foundation

enum SetType: String, CaseIterable, Codable, Identifiable, Sendable {
    case warmup, normal, drop, failure

    var id: String { rawValue }

    var label: String {
        switch self {
        case .warmup: "Warm-up"
        case .normal: "Normal"
        case .drop: "Drop set"
        case .failure: "To failure"
        }
    }

    /// Shown in place of the set number. Normal sets keep their number.
    var letter: String? {
        switch self {
        case .warmup: "W"
        case .normal: nil
        case .drop: "D"
        case .failure: "F"
        }
    }

    /// Used by the overload engine. A drop set is lighter by design, so it says nothing about your next weight.
    var countsTowardTarget: Bool { self == .normal || self == .failure }
    /// Used for weekly sets per muscle. A drop set is still hard work.
    var countsTowardVolume: Bool { self != .warmup }
}
