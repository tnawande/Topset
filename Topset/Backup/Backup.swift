import Foundation

/// Everything you have entered, as one JSON file.
///
/// Field names match the model properties; `BackupTests` fails if a stored property is missing here.
/// Dates are seconds since 1 January 2001, which keeps them exact.
/// Anything added after version 1 must be optional, so older files still open.
struct Backup: Codable, Equatable {
    static let formatName = "topset-backup"
    static let currentVersion = 1

    var format = Self.formatName
    var version = Self.currentVersion
    var exportedAt: Date
    var bodyweightSetting: Double
    var exercises: [ExerciseRecord]
    var templates: [TemplateRecord]
    var workouts: [WorkoutRecord]

    struct ExerciseRecord: Codable, Equatable {
        var key, name, equipment, category, kindRaw, notes: String
        var instructions, imageNames, primaryRaw, secondaryRaw: [String]
        var low, high, restSeconds: Int
        var increment: Double
        var isFavourite, isCustom, isHidden: Bool
        var startingWeight: Double?
        var plateLoaded: Bool?
    }

    struct TemplateRecord: Codable, Equatable {
        var uuid: UUID
        var name: String
        var order: Int
        var isRest: Bool
        var lastUsed: Date?
        var items: [Item]
        struct Item: Codable, Equatable {
            var exerciseKey: String
            var sets, order: Int
        }
    }

    struct WorkoutRecord: Codable, Equatable {
        var uuid: UUID
        var name: String
        var templateID: UUID?
        var startedAt: Date
        var endedAt: Date?
        var isRest: Bool
        var notes: String
        var bodyweight: Double?
        var entries: [EntryRecord]
    }

    struct EntryRecord: Codable, Equatable {
        var uuid: UUID
        var order: Int
        var exerciseKey, exerciseName, kindRaw, notes: String
        var plannedSets: Int
        var finishedAt: Date?
        var targetAction, targetReason: String
        var targetWeight: Double?
        var targetAmounts: [Int]
        var plateauSessions: Int
        var deloadWeight: Double?
        var plateauLow, plateauHigh: Int?
        var sets: [SetRecord]
    }

    struct SetRecord: Codable, Equatable {
        var uuid: UUID
        var order: Int
        var typeRaw: String
        var weight: Double
        var amount: Int
        var repsLeft: Int?
        var isDone: Bool
        var completedAt: Date?
    }

    var setCount: Int { workouts.reduce(0) { $0 + $1.entries.reduce(0) { $0 + $1.sets.filter(\.isDone).count } } }
}

// MARK: Reading and writing files

enum BackupError: LocalizedError, Equatable {
    case notABackup, tooNew, damaged(String), workoutInProgress

    var errorDescription: String? {
        switch self {
        case .notABackup: "This file isn't a Topset backup."
        case .tooNew: "This backup was made by a newer version of Topset. Update the app, then try again."
        case .damaged(let detail): "This backup is damaged, so nothing was changed. \(detail)"
        case .workoutInProgress: "Finish or discard your current workout first."
        }
    }
}

extension Backup {
    private struct Header: Decodable { var format: String; var version: Int }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// Reads and fully checks a file before anything in the app is touched.
    static func decode(_ data: Data) throws -> Backup {
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.format == formatName else {
            throw BackupError.notABackup
        }
        guard header.version <= currentVersion else { throw BackupError.tooNew }
        let backup: Backup
        do { backup = try JSONDecoder().decode(Backup.self, from: data) } catch {
            throw BackupError.damaged("Some of it can't be read.")
        }
        try backup.validate()
        return backup
    }

    private func validate() throws {
        func requireUnique<ID: Hashable>(_ ids: [ID], _ what: String) throws {
            if Set(ids).count != ids.count { throw BackupError.damaged("It lists the same \(what) twice.") }
        }
        let entries = workouts.flatMap(\.entries), sets = entries.flatMap(\.sets)
        try requireUnique(exercises.map(\.key), "exercise")
        try requireUnique(templates.map(\.uuid), "day")
        try requireUnique(workouts.map(\.uuid), "workout")
        try requireUnique(entries.map(\.uuid), "workout exercise")
        try requireUnique(sets.map(\.uuid), "set")
        guard (exercises.map(\.kindRaw) + entries.map(\.kindRaw)).allSatisfy({ ExerciseKind(rawValue: $0) != nil }),
              sets.allSatisfy({ SetType(rawValue: $0.typeRaw) != nil }) else {
            throw BackupError.damaged("It has an unknown exercise or set type.")
        }
        let known = Set(exercises.map(\.key))
        guard (entries.map(\.exerciseKey) + templates.flatMap(\.items).map(\.exerciseKey)).allSatisfy(known.contains) else {
            throw BackupError.damaged("An exercise is missing from it.")
        }
        guard workouts.filter({ $0.endedAt == nil }).count <= 1 else {
            throw BackupError.damaged("It has more than one workout in progress.")
        }
    }
}
