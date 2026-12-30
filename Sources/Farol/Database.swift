import Darwin
import Foundation
import SQLite3

/// The coordinator serializes access to one connection.
final class Database {
    private let handle: OpaquePointer
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    static let maxSnapshotBytes = 256 * 1024 * 1024

    init(_ file: URL) throws {
        let fd = open(file.path, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW | O_CLOEXEC, 0o600)
        if fd >= 0 {
            close(fd)
        } else {
            var info = stat()
            guard errno == EEXIST, lstat(file.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                info.st_uid == geteuid(), info.st_mode & 0o077 == 0, info.st_nlink == 1
            else {
                throw Failure("Unsafe or unavailable database file")
            }
        }

        var db: OpaquePointer?
        // Foundation can shorten /private/var to the /var symlink. SQLite refuses
        // symlinked ancestors under NOFOLLOW. Canonicalize only the parent.
        guard let parent = realpath(file.deletingLastPathComponent().path, nil) else {
            throw Failure("Unavailable database directory")
        }
        defer { free(parent) }
        let path = String(cString: parent) + "/" + file.lastPathComponent
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW, nil) == SQLITE_OK,
            let db
        else {
            sqlite3_close(db)
            throw Failure("Cannot open database")
        }
        handle = db
        sqlite3_busy_timeout(db, 5000)
        try exec("PRAGMA trusted_schema = OFF")
        try exec("PRAGMA foreign_keys = ON")
        try exec("PRAGMA synchronous = FULL")
        try exec("PRAGMA fullfsync = ON")
    }

    deinit { sqlite3_close(handle) }

    @discardableResult
    func exec(_ sql: String, _ args: [Any] = []) throws -> Int {
        try run(sql, args) { _ in }
        return Int(sqlite3_changes(handle))
    }

    func rows(_ sql: String, _ args: [Any] = []) throws -> [Object] {
        var result: [Object] = []
        try run(sql, args) { statement in
            var row: Object = [:]
            for column in 0..<sqlite3_column_count(statement) {
                let name = String(cString: sqlite3_column_name(statement, column))
                switch sqlite3_column_type(statement, column) {
                case SQLITE_INTEGER: row[name] = Int(sqlite3_column_int64(statement, column))
                case SQLITE_FLOAT: row[name] = sqlite3_column_double(statement, column)
                case SQLITE_TEXT:
                    let text = sqlite3_column_text(statement, column)
                    let bytes = UnsafeBufferPointer(
                        start: text, count: Int(sqlite3_column_bytes(statement, column)))
                    row[name] = String(decoding: bytes, as: UTF8.self)
                case SQLITE_BLOB:
                    let count = Int(sqlite3_column_bytes(statement, column))
                    if let bytes = sqlite3_column_blob(statement, column) {
                        row[name] = Data(bytes: bytes, count: count)
                    } else {
                        row[name] = Data()
                    }
                default: row[name] = NSNull()
                }
            }
            result.append(row)
        }
        return result
    }

    private func run(_ sql: String, _ args: [Any], row: (OpaquePointer) -> Void) throws {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let valid = sql.withCString { source in
            var tail: UnsafePointer<CChar>?
            guard sqlite3_prepare_v2(handle, source, -1, &stmt, &tail) == SQLITE_OK, let tail else {
                return false
            }
            return String(cString: tail).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard valid, let stmt, !sql.utf8.contains(0),
            sqlite3_bind_parameter_count(stmt) == args.count
        else {
            throw Failure("Invalid SQLite statement or arguments")
        }
        for (offset, value) in args.enumerated() {
            let index = Int32(offset + 1)
            let status: Int32
            switch value {
            case is NSNull: status = sqlite3_bind_null(stmt, index)
            case let n as Int: status = sqlite3_bind_int64(stmt, index, Int64(n))
            case let n as Double: status = sqlite3_bind_double(stmt, index, n)
            case let s as String:
                guard let count = Int32(exactly: s.utf8.count) else { throw Failure("Text too large") }
                status = sqlite3_bind_text(stmt, index, s, count, Self.transient)
            case let data as Data:
                guard let count = Int32(exactly: data.count) else { throw Failure("Blob too large") }
                status = data.withUnsafeBytes {
                    data.isEmpty
                        ? sqlite3_bind_zeroblob(stmt, index, 0)
                        : sqlite3_bind_blob(stmt, index, $0.baseAddress, count, Self.transient)
                }
            default: throw Failure("Unsupported SQLite argument")
            }
            guard status == SQLITE_OK else { throw Failure("SQLite binding failed") }
        }
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW: row(stmt)
            case SQLITE_DONE: return
            default: throw Failure("SQLite operation failed (\(sqlite3_extended_errcode(handle)))")
            }
        }
    }

    func transaction<T>(_ work: () throws -> T) throws -> T {
        try exec("BEGIN IMMEDIATE")
        do {
            let result = try work()
            try exec("COMMIT")
            return result
        } catch {
            _ = try? exec("ROLLBACK")
            throw error
        }
    }

    private func checkedSize() throws -> Int {
        guard let pages = try rows("PRAGMA page_count").first?["page_count"] as? Int, pages > 0,
            let size = try rows("PRAGMA page_size").first?["page_size"] as? Int, size > 0,
            pages <= Self.maxSnapshotBytes / size,
            try rows("PRAGMA integrity_check(1)").first?["integrity_check"] as? String == "ok",
            try rows("SELECT 1 FROM pragma_foreign_key_check LIMIT 1").isEmpty
        else {
            throw Failure("Invalid or oversized database snapshot")
        }
        return pages * size
    }

    func snapshotData() throws -> Data {
        try transaction {
            let expected = try checkedSize()
            var length: Int64 = 0
            guard let bytes = sqlite3_serialize(handle, "main", &length, 0) else {
                throw Failure("SQLite snapshot failed")
            }
            guard length == expected else {
                sqlite3_free(bytes)
                throw Failure("Incomplete SQLite snapshot")
            }
            // With flags=0 SQLite returns an independent sqlite3_malloc64 allocation.
            return Data(bytesNoCopy: bytes, count: expected, deallocator: .custom { buffer, _ in
                sqlite3_free(buffer)
            })
        }
    }

    func snapshot(to file: URL) throws {
        try Self.install(snapshotData(), to: file)
    }

    static func install(_ data: Data, to file: URL) throws {
        guard !data.isEmpty, data.count <= maxSnapshotBytes else { throw Failure("Invalid snapshot size") }
        var template = Array(
            file.deletingLastPathComponent().appendingPathComponent(".farol.XXXXXX").path.utf8CString)
        let fd = mkstemp(&template)
        guard fd >= 0 else { throw Failure("Cannot stage database") }
        let staging = URL(fileURLWithPath: String(cString: template))
        defer { unlink(staging.path) }
        let output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try output.write(contentsOf: data)
        try output.synchronize()
        try output.close()

        guard try Database(staging).checkedSize() == data.count else { throw Failure("Invalid database size") }
        // A leftover journal could cause SQLite to replay unrelated changes on first open.
        for suffix in ["-journal", "-wal", "-shm"] {
            var info = stat()
            guard lstat(file.path + suffix, &info) == -1, errno == ENOENT else {
                throw Failure("Restore requires a fresh database location")
            }
        }
        guard renamex_np(staging.path, file.path, UInt32(RENAME_EXCL)) == 0 else {
            throw Failure("Cannot publish database at a new location")
        }
    }
}
