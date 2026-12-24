import CryptoKit
import Foundation
import Observation
import SwiftData

/// Opens the database.
///
/// Rules for changing a stored model, so no one loses data:
///  1. Only add properties, and give each a default or make it optional. SwiftData then migrates by itself.
///  2. Never rename, retype or delete a stored property. Add a new one and read the old one as a fallback,
///     the way `SetEntry.type` falls back to `isWarmup`.
///  3. Add the property to `Backup`.
///  4. Record a database with `FixtureRecorder`. `MigrationTests` fails until you do.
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

    /// Opens the database on disk. If this version of the app stores data differently from the one that
    /// last opened it, the files are copied to "Migration Backups" first.
    static func open(at url: URL = ModelConfiguration(schema: schema).url) throws -> ModelContainer {
        let stamp = url.appendingPathExtension("schema")
        let isCurrent = (try? String(contentsOf: stamp, encoding: .utf8)) == schemaHash
        if !isCurrent && FileManager.default.fileExists(atPath: url.path) { try copyBeforeMigration(url) }
        let container = try container(url: url)
        if !isCurrent { try? schemaHash.write(to: stamp, atomically: true, encoding: .utf8) }
        return container
    }

    static func backupFolder(for url: URL) -> URL { url.deletingLastPathComponent().appending(path: "Migration Backups") }

    private static func copyBeforeMigration(_ url: URL) throws {
        let files = FileManager.default, folder = backupFolder(for: url)
        let copy = folder.appending(path: String(format: "%.3f", Date.now.timeIntervalSinceReferenceDate))
        try files.createDirectory(at: copy, withIntermediateDirectories: true)
        // Recent changes can still be in the -wal file, so all three belong together.
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(filePath: url.path + suffix)
            guard files.fileExists(atPath: source.path) else { continue }
            try files.copyItem(at: source, to: copy.appending(path: source.lastPathComponent))
        }
        let copies = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .sorted { (Double($0.lastPathComponent) ?? 0) > (Double($1.lastPathComponent) ?? 0) }
        for old in copies.dropFirst(3) { try? files.removeItem(at: old) }
    }

    /// Every stored property and relationship, one per line.
    static let schemaDescription: String = schema.entities.flatMap { entity in
        entity.attributes.map { "\(entity.name).\($0.name): \($0.valueType)\($0.isUnique ? " unique" : "")" }
            + entity.relationships.map { "\(entity.name).\($0.name) -> \($0.destination) \($0.deleteRule)" }
    }.sorted().joined(separator: "\n") + "\n"

    static let schemaHash: String = SHA256.hash(data: Data(schemaDescription.utf8)).map { String(format: "%02x", $0) }.joined()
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
