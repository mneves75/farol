import CryptoKit
import Darwin
import Foundation

typealias Object = [String: Any]
struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

func sha256(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
func json(_ value: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
}
func object(_ data: Data) throws -> Object {
    guard let parsed = try JSONSerialization.jsonObject(with: data) as? Object else {
        throw Failure("object_required")
    }
    return parsed
}
func timeNow() -> Int { Int(Date().timeIntervalSince1970) }
func ticks() -> Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1e9 }

func checkKeys(_ obj: Object, _ keys: [String]) throws {
    guard Set(obj.keys) == Set(keys) else { throw Failure("missing_or_unknown_fields") }
}
func string(_ o: Object, _ k: String) throws -> String {
    guard let s = o[k] as? String, !s.isEmpty else { throw Failure("missing_\(k)") }
    return s
}
func validName(_ s: String, length: Int = 64) -> Bool {
    s.utf8.count <= length && s.range(of: #"\A[A-Za-z0-9][A-Za-z0-9._-]*\z"#, options: .regularExpression) != nil
}
func digestValue(_ o: Object) throws -> String {
    let s = try string(o, "digest")
    guard s.range(of: #"\A[0-9a-f]{64}\z"#, options: .regularExpression) != nil else {
        throw Failure("invalid_digest")
    }
    return s
}
func readRegular(_ url: URL, limit: Int) throws -> Data {
    let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
    guard fd >= 0 else { throw Failure("file_unavailable") }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    var info = stat()
    guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
        info.st_size >= 0, info.st_size <= limit
    else { throw Failure("invalid_file_size_or_type") }
    let bytes = try handle.read(upToCount: limit + 1) ?? Data()
    guard bytes.count == info.st_size else { throw Failure("file_changed") }
    return bytes
}
func requireDirectory(_ url: URL, uid: uid_t, privateOnly: Bool = true) throws {
    var info = stat()
    guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR, info.st_uid == uid,
        info.st_mode & (privateOnly ? 0o077 : 0o022) == 0
    else { throw Failure("unsafe_directory_\(url.lastPathComponent)") }
}
func makeDirectory(_ url: URL) throws {
    if mkdir(url.path, 0o700) != 0 && errno != EEXIST { throw Failure("cannot_create_directory") }
    try requireDirectory(url, uid: geteuid())
}

struct Staged {
    static let limit = 6 * 1024 * 1024
    let files: [String: Data]
    let base64Files: Object
    let encoded: Data
    let digest: String

    private static func validateNames(_ input: Object) throws {
        guard (1...64).contains(input.count) else { throw Failure("invalid_file_count") }
        var names = Set<String>()
        for name in input.keys {
            guard validName(name, length: 96), names.insert(name.lowercased()).inserted else {
                throw Failure("invalid_bundle")
            }
        }
    }

    init(_ input: Object) throws {
        try Self.validateNames(input)
        var bytes = 0
        var result = [String: Data]()
        for (name, value) in input {
            guard let b64 = value as? String, let data = Data(base64Encoded: b64),
                data.base64EncodedString() == b64
            else { throw Failure("invalid_bundle") }
            bytes += data.count
            guard bytes <= Self.limit else { throw Failure("bundle_too_large") }
            result[name] = data
        }
        files = result
        base64Files = input
        encoded = try json(input)
        digest = sha256(encoded)
    }

    static func read(_ directory: URL) throws -> Object {
        let items = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        guard items.count <= 64 else { throw Failure("too_many_files") }
        var available = limit
        var entries = Object()
        for url in items {
            let file = try readRegular(url, limit: available)
            available -= file.count
            entries[url.lastPathComponent] = file.base64EncodedString()
        }
        // readRegular enforces the byte budget and Foundation produced the Base64 here.
        try validateNames(entries)
        return entries
    }
}

enum Role { case admin, worker, client, observer }
struct Paths {
    let system: Bool
    var mode: String { system ? "system" : "rehearsal" }
    let root: URL
    var state: URL { root.appendingPathComponent("state") }
    var work: URL { root.appendingPathComponent("work") }
    var run: URL { root.appendingPathComponent("run") }
    var socket: String { run.appendingPathComponent("control.sock").path }
    var database: URL { state.appendingPathComponent("jobs.sqlite") }
    var profile: URL { root.appendingPathComponent("profile.json") }

    init(system: Bool) {
        self.system = system
        let home = ProcessInfo.processInfo.environment["FAROL_HOME"] ?? ".farol"
        root =
            URL(fileURLWithPath: system ? "/private/var/db/farol" : home, isDirectory: true).standardizedFileURL
    }

    init(rehearsal directory: URL) {
        system = false
        root = directory
    }

    func role(for uid: uid_t) throws -> Role {
        if !system {
            guard uid == geteuid() else { throw Failure("wrong_uid") }
            return .admin
        }
        if uid == 0 { return .admin }
        guard let name = getpwuid(uid)?.pointee.pw_name else { throw Failure("unknown_identity") }
        switch String(cString: name) {
        case "farolclient": return .client
        case "farolwatch": return .observer
        case "farolworker": return .worker
        default: throw Failure("forbidden")
        }
    }

    func coordinator() throws -> uid_t {
        if !system { return geteuid() }
        guard let uid = getpwnam("farolcoord")?.pointee.pw_uid, uid != 0 else {
            throw Failure("missing_coordinator")
        }
        return uid
    }

    func ownerCheck() throws {
        if system {
            try requireDirectory(root, uid: 0, privateOnly: false)
            var info = stat()
            guard lstat(profile.path, &info) == 0, info.st_uid == 0, info.st_mode & 0o022 == 0 else {
                throw Failure("unsafe_system_profile")
            }
        } else {
            guard geteuid() != 0 else { throw Failure("never_run_rehearsal_as_root") }
            try requireDirectory(root, uid: geteuid())
        }
    }

    func send(_ request: Object) throws -> Object {
        try Transport.send(path: socket, request: request, expectedUID: coordinator())
    }
}

final class Exclusive {
    let fd: Int32
    init(_ url: URL) throws {
        fd = open(url.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Failure("lock_unavailable") }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw Failure("already_running")
        }
    }
    deinit { close(fd) }
}
