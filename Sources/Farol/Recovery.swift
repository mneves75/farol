import CryptoKit
import Foundation

enum Recovery {
    // CryptoKit's combined representation adds a 12-byte nonce and a 16-byte tag.
    static let maxArchiveBytes = Database.maxSnapshotBytes + 28
    private static let context = Data("farol.sqlite.v1".utf8)

    static func seal(database: Database, key: Data) throws -> Data {
        guard key.count == 32 else { throw Failure("Expected a 32-byte recovery key") }
        let box = try AES.GCM.seal(
            database.snapshotData(), using: SymmetricKey(data: key), authenticating: context)
        guard let combined = box.combined else { throw Failure("Cannot encode archive") }
        return combined
    }

    static func restore(archive: Data, key: Data, to file: URL) throws {
        guard key.count == 32, archive.count > 28, archive.count <= maxArchiveBytes else {
            throw Failure("Invalid archive or recovery key size")
        }
        let box = try AES.GCM.SealedBox(combined: archive)
        let data = try AES.GCM.open(box, using: SymmetricKey(data: key), authenticating: context)
        try Database.install(data, to: file)
    }
}
