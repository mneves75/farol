import CryptoKit
import Darwin
import Foundation

let usage = """
    Farol • private job server
      ./farol plan | simulate < examples/mini.json
      ./farol configure PROFILE
      ./farol apply PROFILE PLAN_HASH                 local rehearsal only
      ./farol serve                                  foreground coordinator
      ./farol worker [--once]                        foreground executor
      ./farol capabilities | doctor | explain | list
      ./farol submit EPOCH ID canary
      ./farol stage EPOCH DIRECTORY
      ./farol inspect DIGEST
      ./farol approve EPOCH DIGEST RECIPE TEST1,TEST2
      ./farol submit EPOCH ID RECIPE DIGEST
      ./farol status ID | artifact ID | cancel EPOCH ID
      ./farol revoke EPOCH DIGEST | prune EPOCH | expire-results EPOCH
      ./farol drain | stop | qualify EPOCH | resume EPOCH
      ./farol resolve EPOCH ID abandon-after-cleanup|retry-after-cleanup
      ./farol backup NEW_ARCHIVE < KEY | restore ARCHIVE < KEY
      ./farol rpc                                    one restricted JSON request
      ./farol desktop status | desktop guidance --attended
    Default home is .farol under the current directory. Set FAROL_HOME to change it.
    System services use farold --system and ignore FAROL_HOME. See docs/DEPLOY.md.
    """

func cliRequest(_ args: [String]) throws -> Object {
    let op = args[0]
    var request: Object = ["op": op]
    var fields: [String]
    switch op {
    case "doctor", "capabilities", "list", "drain", "stop", "explain": fields = []
    case "qualify", "resume", "prune", "expire-results": fields = ["epoch"]
    case "status", "artifact": fields = ["id"]
    case "stage": fields = ["epoch", "directory"]
    case "inspect": fields = ["digest"]
    case "approve": fields = ["epoch", "digest", "recipe", "expected"]
    case "revoke": fields = ["epoch", "digest"]
    case "submit": fields = args.count == 4 ? ["epoch", "id", "recipe"] : ["epoch", "id", "recipe", "digest"]
    case "resolve": fields = ["epoch", "id", "action"]
    case "cancel": fields = ["epoch", "id"]
    default: throw Failure("unknown_command")
    }
    guard args.count == fields.count + 1 else { throw Failure("wrong_arguments") }
    for (key, value) in zip(fields, args.dropFirst()) {
        switch key {
        case "directory": request["files"] = try Staged.read(URL(fileURLWithPath: value))
        case "expected": request[key] = value.components(separatedBy: ",")
        default: request[key] = value
        }
    }
    return request
}

func gatewayRequest() throws -> Object {
    guard ProcessInfo.processInfo.environment["SSH_ORIGINAL_COMMAND", default: ""].isEmpty else {
        throw Failure("remote_commands_disabled")
    }
    let limit = 10 << 20
    var bytes = Data()
    while bytes.count <= limit {
        guard let chunk = try FileHandle.standardInput.read(upToCount: 65536), !chunk.isEmpty else { break }
        bytes.append(chunk)
        if chunk.contains(10) { break }
    }
    guard bytes.count <= limit, bytes.firstIndex(of: 10).map({ $0 == bytes.count - 1 }) ?? true else {
        throw Failure("invalid_rpc_frame")
    }
    let request = try object(bytes)
    guard let op = request["op"] as? String,
        ["capabilities", "doctor", "list", "status", "artifact", "cancel", "stage", "submit", "explain"].contains(
            op)
    else { throw Failure("forbidden_operation") }
    return request
}

func backupCommand(_ op: String, _ paths: Paths, _ policy: Policy, _ archive: URL) throws -> Object {
    guard geteuid() == (try paths.coordinator()), geteuid() != 0 else { throw Failure("run_as_coordinator") }
    try requireDirectory(paths.state, uid: geteuid())
    guard isatty(STDIN_FILENO) == 0,
        let key = try FileHandle.standardInput.read(upToCount: 33), key.count == 32,
        (try FileHandle.standardInput.read(upToCount: 1) ?? Data()).isEmpty
    else {
        throw Failure("supply_32_random_bytes_via_stdin")
    }
    if op == "backup" {
        guard FileManager.default.fileExists(atPath: paths.database.path) else {
            throw Failure("missing_database")
        }
        let database = try Database(paths.database)
        let data = try Recovery.seal(database: database, key: key)
        let temp = archive.deletingLastPathComponent().appendingPathComponent(".farol-" + UUID().uuidString)
        let fd = open(temp.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw Failure("archive_unavailable") }
        defer { unlink(temp.path) }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try file.write(contentsOf: data)
        try file.synchronize()
        try file.close()
        guard renamex_np(temp.path, archive.path, UInt32(RENAME_EXCL)) == 0 else {
            throw Failure("archive_destination_unavailable")
        }
        var receipt: Object = [
            "ok": true, "archiveSHA256": sha256(data), "bytes": data.count, "profile": policy.digest,
            "at": timeNow(),
        ]
        receipt["epoch"] = try database.rows("SELECT epoch FROM config").first?["epoch"]
        try json(receipt).write(to: paths.state.appendingPathComponent("last-export.json"), options: .atomic)
        return receipt
    }
    let lock = try Exclusive(paths.state.appendingPathComponent("coordinator.lock"))
    defer { withExtendedLifetime(lock) {} }
    guard !FileManager.default.fileExists(atPath: paths.database.path) else {
        throw Failure("restore_requires_fresh_home")
    }
    let staging = paths.state.appendingPathComponent("restore-" + UUID().uuidString)
    let data = try readRegular(archive, limit: Recovery.maxArchiveBytes)
    try Recovery.restore(archive: data, key: key, to: staging)
    defer { unlink(staging.path) }
    let database = try Database(staging)
    try Coordinator.isolateRestore(database, policy: policy, mode: paths.mode)
    try database.snapshot(to: paths.database)
    return ["ok": true, "drained": true, "qualified": false, "archiveSHA256": sha256(data)]
}

func runCLI(_ args: [String], paths: Paths) throws -> Object {
    let op = args[0]
    if op == "desktop", !paths.system {
        return try Desktop.guide(Array(args.dropFirst()))
    }
    if op == "configure" || op == "apply" {
        guard args.count == (op == "apply" ? 3 : 2) else { throw Failure("wrong_arguments") }
        return try configure(
            paths, profile: URL(fileURLWithPath: args[1]), approval: op == "apply" ? args[2] : nil)
    }
    try paths.ownerCheck()
    switch op {
    case "serve":
        guard args.count == 1, geteuid() != 0, try paths.coordinator() == geteuid() else {
            throw Failure("wrong_coordinator")
        }
        try requireDirectory(paths.state, uid: geteuid())
        try requireDirectory(paths.run, uid: geteuid(), privateOnly: !paths.system)
        let lock = try Exclusive(paths.state.appendingPathComponent("coordinator.lock"))
        defer { withExtendedLifetime(lock) {} }
        let coordinator = try Coordinator(paths: paths, policy: Policy(url: paths.profile))
        try Transport.serve(path: paths.socket, mode: paths.system ? 0o666 : 0o600, handler: coordinator.handle)
    case "worker":
        guard args.count == 1 || args == ["worker", "--once"] else { throw Failure("wrong_arguments") }
        return try Worker(paths: paths, policy: Policy(url: paths.profile)).run(once: args.count == 2)
    case "backup", "restore":
        guard args.count == 2 else { throw Failure("wrong_arguments") }
        return try backupCommand(op, paths, Policy(url: paths.profile), URL(fileURLWithPath: args[1]))
    case "rpc":
        guard args.count == 1 else { throw Failure("wrong_arguments") }
        return try paths.send(gatewayRequest())
    default:
        return try paths.send(cliRequest(args))
    }
}

umask(0o077)
signal(SIGPIPE, SIG_IGN)
var args = Array(CommandLine.arguments.dropFirst())
let systemMode = args.first == "--system"
if systemMode { args.removeFirst() }
if args.isEmpty || ["help", "--help", "-h"].contains(args[0]) {
    print(usage)
    exit(0)
}
do {
    let reply = try runCLI(args, paths: Paths(system: systemMode))
    FileHandle.standardOutput.write(try json(reply) + Data([10]))
    exit(reply["ok"] as? Bool == true ? 0 : 1)
} catch {
    let message = (error as? Failure)?.description ?? "operation_failed"
    let bytes = try! json(["ok": false, "error": message] as Object)
    FileHandle.standardOutput.write(bytes + Data([10]))
    exit(1)
}
