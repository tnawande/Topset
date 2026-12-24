import Foundation
import SQLite3
import SwiftData
import Testing
@testable import Topset

private final class BundleMarker {}

/// Opens databases written by earlier versions of the app and checks that nothing is lost.
@MainActor struct MigrationTests {
    /// The newest recorded schema. After a model change: add 1, then record `schema-N` with `FixtureRecorder`.
    nonisolated static let latest = 2

    static func fixture(_ version: Int, _ type: String) throws -> URL {
        try #require(Bundle(for: BundleMarker.self).url(forResource: "schema-\(version)", withExtension: type),
                     "Missing Fixtures/schema-\(version).\(type)")
    }

    private func withCopy(of version: Int, _ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "default.store")
        try FileManager.default.copyItem(at: Self.fixture(version, "store"), to: url)
        try body(url)
    }

    /// Compares the raw database before and after: every table, row and column must still hold the same value.
    @Test(arguments: 1...latest) func everyStoredValueSurvives(_ version: Int) throws {
        try withCopy(of: version) { url in
            let before = try RawDatabase(url).tables()
            #expect(before["ZSETENTRY"]?.count == 16)
            do {
                let container = try Persistence.open(at: url)
                #expect(try container.mainContext.fetchCount(FetchDescriptor<SetEntry>()) == 16)
            }
            let after = try RawDatabase(url).tables()
            for (table, rows) in before {
                #expect(after[table]?.count == rows.count, "\(table) changed size")
                for (id, row) in rows {
                    for (column, value) in row {
                        #expect(after[table]?[id]?[column] == value, "\(table) row \(id) \(column)")
                    }
                }
            }
        }
    }

    @Test func warmupsFromBeforeSetTypesStayWarmups() throws {
        try withCopy(of: 1) { url in
            let container = try Persistence.open(at: url) // Must outlive its context.
            let context = container.mainContext
            let entries = try context.fetch(FetchDescriptor<WorkoutEntry>())
            #expect(entries.count == 4)
            for entry in entries {
                #expect(entry.sortedSets.map(\.type) == [.warmup, .normal, .normal, .normal])
                #expect(entry.sortedSets.map(\.weight) == [65, 137.5, 137.5, 137.5])
            }
        }
    }

    @Test(arguments: 1...latest) func theAppKeepsWorkingOnMigratedData(_ version: Int) throws {
        try withCopy(of: version) { url in
            let container = try Persistence.open(at: url)
            let flow = WorkoutFlow(context: container.mainContext)
            #expect(container.mainContext.exercise("custom-0001")?.notes == "Seat 4, thumbless grip")

            // The workout that was in progress picks up at the right set and can be finished.
            let running = try #require(flow.active())
            let next = try #require(running.sortedEntries[0].nextSet)
            #expect(next.order == 2 && next.amount == 7)
            flow.setType(next, .drop)
            flow.log(next)
            flow.finish(running, updateTemplate: false)
            #expect(flow.history("Barbell_Bench_Press_-_Medium_Grip").count == 2)

            // And it can be exported and read back.
            let backup = try BackupStore(context: container.mainContext).snapshot(bodyweight: 0)
            #expect(try Backup.decode(backup.encoded()) == backup)
        }
    }

    @Test func theOldDatabaseIsCopiedOncePerSchemaChange() throws {
        try withCopy(of: 1) { url in
            let folder = Persistence.backupFolder(for: url)
            func copies() -> [URL] { (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] }
            _ = try Persistence.open(at: url)
            #expect(copies().count == 1)
            _ = try Persistence.open(at: url)
            #expect(copies().count == 1)
            // The copy is the untouched original.
            let copy = try #require(copies().first).appending(path: url.lastPathComponent)
            #expect(try Data(contentsOf: copy) == Data(contentsOf: Self.fixture(1, "store")))
        }
    }

    @Test func aNewInstallMakesNoCopy() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "default.store")
        _ = try Persistence.open(at: url)
        #expect(!FileManager.default.fileExists(atPath: Persistence.backupFolder(for: url).path))
    }

    /// Fails as soon as a stored model changes, until a database in the new schema is recorded.
    @Test func modelChangesNeedARecordedDatabase() throws {
        let recorded = try String(contentsOf: Self.fixture(Self.latest, "txt"), encoding: .utf8)
        #expect(Persistence.schemaDescription == recorded, """
            A stored model changed. Follow the rules in Persistence.swift, then raise `latest` and record \
            schema-\(Self.latest + 1) with FixtureRecorder. Never edit an existing fixture.
            """)
    }
}

/// Reads a database with SQLite directly, so the checks don't depend on SwiftData.
private struct RawDatabase {
    let url: URL
    init(_ url: URL) throws { self.url = url }

    /// table → row id → column → value
    func tables() throws -> [String: [String: [String: String]]] {
        var database: OpaquePointer?
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { throw CocoaError(.fileReadCorruptFile) }
        defer { sqlite3_close(database) }
        // Our own tables start with Z; Z_ and the rest are Core Data's bookkeeping.
        let names = rows("SELECT name FROM sqlite_master WHERE type = 'table'", database).compactMap { $0["name"] }
            .filter { $0.hasPrefix("Z") && !$0.hasPrefix("Z_") }
        var result: [String: [String: [String: String]]] = [:]
        for name in names {
            for var row in rows("SELECT * FROM \(name)", database) {
                let id = row["Z_PK"] ?? "?"
                row = row.filter { !$0.key.hasPrefix("Z_") }
                result[name, default: [:]][id] = row
            }
        }
        return result
    }

    private func rows(_ query: String, _ database: OpaquePointer?) -> [[String: String]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        var result: [[String: String]] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            var row: [String: String] = [:]
            for index in 0..<sqlite3_column_count(statement) {
                let value: String
                switch sqlite3_column_type(statement, index) {
                case SQLITE_NULL: value = "null"
                case SQLITE_BLOB:
                    let count = Int(sqlite3_column_bytes(statement, index))
                    value = sqlite3_column_blob(statement, index).map { Data(bytes: $0, count: count).base64EncodedString() } ?? ""
                case SQLITE_FLOAT: value = String(sqlite3_column_double(statement, index))
                default: value = String(cString: sqlite3_column_text(statement, index))
                }
                row[String(cString: sqlite3_column_name(statement, index))] = value
            }
            result.append(row)
        }
        return result
    }
}
