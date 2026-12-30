import Darwin
import Foundation

struct Policy {
    let canonical: Data
    let digest: String
    let threads: Int
    let maxQueue: Int
    let timeout: Int
    let reserve: Int
    let attempts: Int
    let optional: Set<String>

    init(data: Data) throws {
        let obj = try object(data)
        let limits = obj["limits"] as? Object ?? [:]
        func integer(_ key: String, _ range: ClosedRange<Int>) throws -> Int {
            guard let n = limits[key] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                String(cString: n.objCType) != "d", range.contains(n.intValue),
                n.stringValue == String(n.intValue)
            else { throw Failure("invalid_limit_\(key)") }
            return n.intValue
        }
        try checkKeys(
            limits,
            [
                "maxHeavyJobs", "maxBuildThreads", "maxTestWorkers", "reserveGiB", "maxQueue",
                "maxAttemptsForPureJobs", "defaultTimeoutSeconds",
            ])
        _ = try integer("maxHeavyJobs", 1...1)
        _ = try integer("maxTestWorkers", 1...4)
        threads = try integer("maxBuildThreads", 1...8)
        maxQueue = try integer("maxQueue", 1...64)
        timeout = try integer("defaultTimeoutSeconds", 1...3600)
        reserve = try integer("reserveGiB", 20...65536)
        attempts = try integer("maxAttemptsForPureJobs", 1...2)

        let services = obj["services"] as? Object ?? [:]
        var allowed = Set<String>()
        for (key, recipe) in [("linuxGuest", "linux.offline"), ("localModel", "model.local")] {
            if services[key] as? String == "qualified" { allowed.insert(recipe) }
        }
        optional = allowed
        let contract: Object = [
            "schema": "farol.host.proposal.v1", "profile": "mini-private",
            "platform": [
                "reference": ["version": "27.3", "build": "26C62"],
                "candidate": ["version": "27.3.1", "build": "26C91"],
                "securityReviewBeforeUse": true, "requireFileVault": true,
                "allowAutomaticLogin": false, "power": "choose-after-model-check",
            ] as Object,
            "services": [
                "hostHealth": "required", "encryptedBackup": "required", "remoteLogin": "manual-private-only",
                "nativeWorker": "reviewed-inputs-only",
                "linuxGuest": allowed.contains("linux.offline") ? "qualified" : "disabled",
                "localModel": allowed.contains("model.local") ? "qualified" : "disabled",
                "desktop": "disabled", "fileSharing": "disabled", "contentCaching": "disabled",
            ],
            "limits": limits,
            "network": ["publicIngress": false, "newListeners": [], "cloudInference": false] as Object,
            "recovery": ["mode": "operator-assisted", "restoreRequiresReconciliation": true] as Object,
        ]
        canonical = try json(contract)
        guard try json(obj) == canonical else { throw Failure("unsupported_profile_or_setting") }
        digest = sha256(canonical)
    }
    init(url: URL) throws { try self.init(data: readRegular(url, limit: 65_536)) }

    func allows(_ recipe: String, system: Bool) -> Bool {
        recipe == "canary" || recipe == "swift.test" || (system && optional.contains(recipe))
    }
}

// A rehearsal never installs host services or changes existing machine settings.
func configure(_ paths: Paths, profile: URL, approval: String?) throws -> Object {
    guard !paths.system, geteuid() != 0 else { throw Failure("rehearsal_only") }
    let policy = try Policy(url: profile)
    let exists = FileManager.default.fileExists(atPath: paths.root.path)
    if exists { try paths.ownerCheck() }
    let fm = FileManager.default
    let target = paths.profile
    let receipt = paths.root.appendingPathComponent("receipt.json")
    let intent = paths.root.appendingPathComponent("intent.json")
    let installed = fm.fileExists(atPath: target.path)
    let hasReceipt = fm.fileExists(atPath: receipt.path)
    let prior = installed ? sha256(try readRegular(target, limit: 65536)) : "-"
    if hasReceipt {
        let saved = try object(readRegular(receipt, limit: 8192))
        guard saved["installed"] as? String == prior else { throw Failure("configuration_drift") }
    } else if installed {
        guard let pending = try? object(readRegular(intent, limit: 8192)),
            pending["installed"] as? String == prior, prior == policy.digest
        else { throw Failure("foreign_profile") }
    }
    guard !installed || prior == policy.digest else { throw Failure("use_fresh_rehearsal_for_changed_profile") }
    var changes = [String]()
    for directory in [paths.run, paths.state, paths.work] {
        if fm.fileExists(atPath: directory.path) {
            try requireDirectory(directory, uid: geteuid())
        } else {
            changes.append("create_" + directory.lastPathComponent)
        }
    }
    if !installed { changes.append("install_profile") }
    if !hasReceipt { changes.append("record_receipt") }
    let plan: Object = [
        "path": paths.root.path, "uid": Int(geteuid()), "current": prior, "desired": policy.digest,
        "changes": changes, "mode": "rehearsal", "schema": 1,
    ]
    let hash = sha256(try json(plan))
    if let approval {
        guard hash == approval else { throw Failure("stale_or_wrong_approval") }
        if !changes.isEmpty {
            try makeDirectory(paths.root)
            let lock = try Exclusive(paths.root.appendingPathComponent("configure.lock"))
            defer { withExtendedLifetime(lock) {} }
            let record = try json(["installed": policy.digest, "plan": hash, "time": timeNow()] as Object)
            try record.write(to: intent, options: .atomic)
            for dir in [paths.run, paths.state, paths.work] { try makeDirectory(dir) }
            if !installed { try policy.canonical.write(to: target, options: .withoutOverwriting) }
            guard try sha256(readRegular(target, limit: 65536)) == policy.digest else {
                throw Failure("verify_failed")
            }
            try record.write(to: receipt, options: .atomic)
            try fm.removeItem(at: intent)
        }
    }
    return plan.merging(["ok": true, "planHash": hash, "applied": approval != nil] as Object) { _, b in b }
}

func resourceBlockers(_ paths: Paths, policy: Policy) -> [String] {
    var blockers = [String]()
    if let free = try? FileManager.default.attributesOfFileSystem(forPath: paths.state.path)[.systemFreeSize]
        as? NSNumber
    {
        if free.int64Value < Int64(policy.reserve + 2) * 1_073_741_824 { blockers.append("disk_reserve") }
    } else {
        blockers.append("unknown_capacity")
    }
    switch ProcessInfo.processInfo.thermalState {
    case .serious, .critical: blockers.append("thermal_pressure")
    default: break
    }
    var level: Int32 = 0
    var size = MemoryLayout.size(ofValue: level)
    if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
        if level > (paths.system ? 1 : 2) { blockers.append("memory_pressure") }
    } else if paths.system {
        blockers.append("unknown_pressure")
    }
    return blockers
}

func liveInventory(at file: URL) throws -> Object {
    let p = Process()
    p.executableURL = file
    p.arguments = ["plan"]
    p.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"]
    let output = Pipe()
    p.standardOutput = output
    p.standardError = FileHandle.nullDevice
    try p.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    let probe = try object(data)
    guard p.terminationReason == .exit, [0, 2].contains(p.terminationStatus),
        probe["source"] as? String == "live",
        probe["result"] as? String == (p.terminationStatus == 0 ? "rehearsal_only" : "blocked")
    else { throw Failure("invalid_host_probe") }
    return probe
}

func systemProbe() throws -> String {
    let probe = try liveInventory(at: URL(fileURLWithPath: "/usr/local/libexec/farol/probe.zsh"))
    guard probe["result"] as? String == "rehearsal_only",
        probe["track"] as? String == "patch_candidate", let facts = probe["inventory"] as? Object,
        let build = facts["build"] as? String
    else { throw Failure("host_not_qualified") }
    return build
}
