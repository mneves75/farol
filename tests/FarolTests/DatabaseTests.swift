import Foundation
import XCTest

@testable import Farol

final class DatabaseTests: XCTestCase {
    private func fixture() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory
    }

    func testBoundValuesAndRollback() throws {
        let database = try Database(fixture().appendingPathComponent("test.db"))
        try database.exec(
            "CREATE TABLE records (id INTEGER PRIMARY KEY, name TEXT, score REAL, blob BLOB, missing)")
        let sql = "INSERT INTO records VALUES (?, ?, ?, ?, ?)"
        let values: [Any] = [5, "ação\0'?", 3.5, Data(), NSNull()]
        XCTAssertThrowsError(
            try database.transaction {
                try database.exec(sql, values)
                try database.exec(sql, values)
            })
        XCTAssertTrue(try database.rows("SELECT * FROM records").isEmpty)
        XCTAssertThrowsError(try database.exec(sql, [5]))
        XCTAssertThrowsError(try database.exec("SELECT 1; SELECT 2"))
        XCTAssertEqual(try database.exec(sql, values), 1)
        let row = try XCTUnwrap(database.rows("SELECT * FROM records WHERE id = ?", [5]).first)
        XCTAssertEqual(row["name"] as? String, "ação\0'?")
        XCTAssertEqual(row["score"] as? Double, 3.5)
        XCTAssertEqual(row["blob"] as? Data, Data())
        XCTAssertTrue(row["missing"] is NSNull)
    }

    func testRestoreAuthenticatesAndPublishesOnce() throws {
        let directory = try fixture()
        let source = try Database(directory.appendingPathComponent("source.db"))
        try source.exec("CREATE TABLE artifacts (payload BLOB)")
        let payload = Data("sample binary artifact".utf8)
        try source.exec("INSERT INTO artifacts VALUES (?)", [payload])
        let key = Data(repeating: 1, count: 32)
        let archive = try Recovery.seal(database: source, key: key)
        try source.exec("INSERT INTO artifacts VALUES (?)", [Data()])
        var changed = archive
        changed[changed.count - 1] ^= 1
        let destination = directory.appendingPathComponent("restore.db")
        XCTAssertThrowsError(try Recovery.restore(archive: changed, key: key, to: destination))
        XCTAssertThrowsError(
            try Recovery.restore(archive: archive, key: Data(repeating: 2, count: 32), to: destination))
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
        let wal = destination.path + "-wal"
        try Data().write(to: URL(fileURLWithPath: wal))
        XCTAssertThrowsError(try Recovery.restore(archive: archive, key: key, to: destination))
        try FileManager.default.removeItem(atPath: wal)
        try Recovery.restore(archive: archive, key: key, to: destination)
        let restored = try Database(destination)
        XCTAssertEqual(try restored.rows("SELECT payload FROM artifacts").first?["payload"] as? Data, payload)
        let second = try Recovery.seal(database: source, key: key)
        XCTAssertThrowsError(try Recovery.restore(archive: second, key: key, to: destination))
        XCTAssertEqual(try Database(destination).rows("SELECT * FROM artifacts").count, 1)
        let attributes = try FileManager.default.attributesOfItem(atPath: destination.path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o600)
    }
}
