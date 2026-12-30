import Darwin
import Foundation

final class Coordinator {
    let db: Database
    let policy: Policy
    let paths: Paths
    let epoch: String
    let boot = UUID().uuidString
    private let lock = NSLock()
    private var lastHostCheck = -Double.infinity
    private(set) var hostReady = false
    var lastPoll = -Double.infinity
    var lastCanary = -Double.infinity
    var nextCanary = 0.0
    var workerInfo: [String: String] = [:]
    var canaryTool = ""
    var now: () -> Double = ticks

    init(paths: Paths, policy: Policy) throws {
        self.paths = paths
        self.policy = policy
        db = try Database(paths.database)
        try db.exec(
            "CREATE TABLE IF NOT EXISTS config (singleton INTEGER PRIMARY KEY CHECK(singleton=1), epoch TEXT, policy TEXT, drained INTEGER, qualified INTEGER, mode TEXT NOT NULL)"
        )
        try db.exec(
            "INSERT OR IGNORE INTO config VALUES(1,?,?,?,?,?)",
            [UUID().uuidString, policy.digest, paths.system ? 1 : 0, paths.system ? 0 : 1, paths.mode])
        guard let c = try db.rows("SELECT * FROM config").first, c["policy"] as? String == policy.digest,
            c["mode"] as? String == paths.mode, let value = c["epoch"] as? String
        else { throw Failure("profile_mismatch") }
        epoch = value
        try db.exec(
            """
            CREATE TABLE IF NOT EXISTS bundles(
              digest TEXT PRIMARY KEY, contents BLOB NOT NULL, created INTEGER,
              recipe TEXT, expected BLOB, engine TEXT)
            """)
        try db.exec(
            """
            CREATE TABLE IF NOT EXISTS jobs(
              id TEXT PRIMARY KEY, recipe TEXT NOT NULL, digest TEXT, created INTEGER,
              state TEXT, attempt INTEGER DEFAULT 0, token TEXT, deadline REAL,
              started REAL, engine TEXT, expected BLOB, receipt BLOB, artifact BLOB,
              reason TEXT, cancelled INTEGER DEFAULT 0, finished INTEGER, imported INTEGER NOT NULL DEFAULT 0)
            """)
        try db.exec("CREATE INDEX IF NOT EXISTS state_idx ON jobs(state,created)")
        try db.exec(
            "UPDATE jobs SET state='held', reason='coordinator_restart', token=NULL WHERE state='running'")
    }

    static func isolateRestore(_ db: Database, policy: Policy, mode: String) throws {
        try db.transaction {
            guard let config = try db.rows("SELECT * FROM config").first,
                config["policy"] as? String == policy.digest, config["mode"] as? String == mode else {
                throw Failure("restore_requires_matching_profile")
            }
            try db.exec("UPDATE config SET epoch=?, qualified=0, drained=1", [UUID().uuidString])
            try db.exec("UPDATE bundles SET recipe=NULL,expected=NULL,engine=NULL")
            try db.exec("UPDATE jobs SET imported=1")
            try db.exec(
                "UPDATE jobs SET state='held',reason='restored',token=NULL WHERE state IN ('running','queued','held')"
            )
        }
    }

    func handle(_ uid: uid_t, _ request: Object) throws -> Object {
        lock.lock()
        defer { lock.unlock() }
        let peer = try paths.role(for: uid)
        // In rehearsal a worker shares the coordinator UID. The CLI gateway never exposes worker verbs.
        let op = try string(request, "op")
        let role: Role = !paths.system && ["pull", "pulse", "finish"].contains(op) ? .worker : peer
        return try dispatch(role, request)
    }

    func dispatch(_ role: Role, _ r: Object) throws -> Object {
        let op = try string(r, "op")
        let permitted: Bool
        switch op {
        case "doctor": permitted = role != .worker
        case "capabilities", "submit", "status", "cancel", "artifact", "list", "stage", "explain":
            permitted = role == .client || role == .admin
        case "pull", "pulse", "finish": permitted = role == .worker
        case "approve", "inspect", "drain", "resume", "qualify", "resolve", "revoke", "stop", "prune", "expire-results":
            permitted = role == .admin
        default: permitted = false
        }
        guard permitted else { throw Failure("forbidden_operation") }
        if ["submit", "stage", "cancel", "qualify", "resolve", "approve", "resume", "revoke", "prune", "expire-results"].contains(
            op)
        {
            guard r["epoch"] as? String == epoch else { throw Failure("stale_epoch") }
        }
        let t = now()
        if paths.system && t - lastHostCheck >= 60 {
            hostReady = (try? systemProbe()) != nil
            lastHostCheck = t
        }
        // Expiry and restart quarantine the slot even if the caller's operation fails.
        if try !db.rows("SELECT 1 FROM jobs WHERE state='running' AND deadline<=?", [t]).isEmpty {
            try db.exec(
                "UPDATE jobs SET state='held',reason='lease_expired',token=NULL WHERE state='running' AND deadline<=?",
                [t])
        }
        let answer = try db.transaction { () -> Object in
            switch op {
            case "doctor", "capabilities", "explain":
                try checkKeys(r, ["op"])
                return try health(details: op != "doctor")
            case "stage", "inspect", "approve", "revoke", "prune", "expire-results": return try manageBundle(op, r)
            case "submit": return try submit(r)
            case "status", "artifact", "cancel", "list": return try clientAction(op, r)
            case "pull", "pulse", "finish": return try workerAction(op, r)
            default: return try administer(op, r)
            }
        }
        return answer.merging(["ok": true]) { _, v in v }
    }

    func counters() throws -> Object {
        guard
            let row = try db.rows(
                """
                SELECT drained,qualified,
                  (SELECT COUNT(*) FROM jobs WHERE state='queued') AS queued,
                  (SELECT COUNT(*) FROM jobs WHERE state='running') AS active,
                  (SELECT COUNT(*) FROM jobs WHERE state='held') AS held FROM config
                """
            ).first
        else { throw Failure("missing_config") }
        return row
    }

    // Both admission paths run inside dispatch's transaction.
    func requireQueueSpace(_ counts: Object) throws {
        guard let count = counts["queued"] as? Int, count < policy.maxQueue else { throw Failure("queue_full") }
    }

    func blockers(_ counts: Object) -> [String] {
        var reasons = resourceBlockers(paths, policy: policy)
        if paths.system && !hostReady { reasons.append("host_not_qualified") }
        if (try? Policy(url: paths.profile).digest) != policy.digest { reasons.append("profile_drift") }
        if counts["qualified"] as? Int != 1 { reasons.append("qualification_required") }
        if counts["drained"] as? Int != 0 { reasons.append("drained") }
        if counts["held"] as? Int != 0 { reasons.append("reconciliation_required") }
        return reasons
    }

    func health(details: Bool) throws -> Object {
        var info = try counters()
        var reasons = blockers(info)
        let busy = info["active"] as? Int == 1
        if now() - lastPoll > 15 { reasons.append("worker_offline") }
        let hasProof = now() - lastCanary < 3600 && workerInfo["canary"] == canaryTool && !canaryTool.isEmpty
        if !hasProof { reasons.append("canary_required") }
        info["drained"] = info["drained"] as? Int == 1
        info["qualified"] = info["qualified"] as? Int == 1
        info["mode"] = paths.mode
        info["epoch"] = epoch
        info["boot"] = boot
        info["profileDigest"] = policy.digest
        info["clientScope"] = paths.system ? "single-service-account" : "same-uid"
        if let oldest = try db.rows("SELECT min(created) AS oldest FROM jobs WHERE state='queued'")
            .first?["oldest"] as? Int
        {
            info["oldestQueuedSeconds"] = max(0, timeNow() - oldest)
        }
        if let bytes = try? FileManager.default.attributesOfFileSystem(forPath: paths.state.path)[.systemFreeSize]
            as? NSNumber
        {
            info["freeGiB"] = bytes.int64Value / 1_073_741_824
        }
        info["capacity"] = [
            "heavySlots": 1, "maxQueue": policy.maxQueue, "buildThreads": policy.threads,
            "diskFloorGiB": policy.reserve, "jobAllowanceGiB": 2, "timeoutSeconds": policy.timeout,
        ]
        let backup = paths.state.appendingPathComponent("last-export.json")
        if let stamp = try? object(readRegular(backup, limit: 2048)),
            stamp["epoch"] as? String == epoch, let when = stamp["at"] as? Int, when <= timeNow()
        {
            info["lastExportAgeSeconds"] = timeNow() - when
            info["backup"] = timeNow() - when < 86400 ? "exported_not_restore_verified" : "overdue"
        } else {
            info["backup"] = "no_export_recorded"
        }
        info["reasons"] = reasons
        info["healthy"] = reasons.isEmpty
        info["observedAt"] = timeNow()
        info["canaryAgeSeconds"] = lastCanary.isFinite ? Int(max(0, now() - lastCanary)) as Any : NSNull()
        if details {
            var recipes = Object()
            for recipe in ["canary", "swift.test", "linux.offline", "model.local", "desktop.guide", "publish"] {
                var failures = reasons.filter { recipe != "canary" || $0 != "canary_required" }
                if !policy.allows(recipe, system: paths.system) {
                    failures.append("disabled_by_policy")
                } else if workerInfo[recipe] == nil {
                    failures.append("worker_not_ready")
                }
                if busy { failures.append("busy") }
                recipes[recipe] =
                    ["available": failures.isEmpty, "reasons": failures, "needsApproval": recipe != "canary"]
                    as Object
            }
            info["recipes"] = recipes
            info["validForSeconds"] = 10
            info["freeSlots"] = !busy && reasons.isEmpty ? 1 : 0
        }
        return info
    }

    func job(_ id: String) throws -> Object {
        guard validName(id),
            let row = try db.rows(
                "SELECT id,recipe,digest,state,attempt,created,finished,reason,receipt,imported FROM jobs WHERE id=?", [id]
            ).first
        else {
            throw Failure("unknown_job")
        }
        var result = row
        result["imported"] = row["imported"] as? Int == 1
        if let data = row["receipt"] as? Data { result["receipt"] = try object(data) }
        return result
    }

    func clientAction(_ op: String, _ r: Object) throws -> Object {
        if op == "list" {
            try checkKeys(r, ["op"])
            return [
                "jobs": try db.rows(
                    "SELECT id,recipe,created,state,attempt,reason,imported FROM jobs ORDER BY rowid DESC LIMIT 100")
            ]
        }
        try checkKeys(r, op == "cancel" ? ["op", "id", "epoch"] : ["op", "id"])
        let id = try string(r, "id")
        var result = try job(id)
        if op == "artifact" {
            if result["state"] as? String == "expired" { throw Failure("result_expired") }
            guard result["state"] as? String == "succeeded",
                let receipt = result["receipt"] as? Object,
                let data = try db.rows("SELECT artifact FROM jobs WHERE id=?", [id]).first?["artifact"] as? Data,
                receipt["artifactSHA256"] as? String == sha256(data)
            else { throw Failure("missing_or_corrupt_artifact") }
            result["artifact"] = data.base64EncodedString()
        } else if op == "cancel" {
            try db.exec("UPDATE jobs SET cancelled=1 WHERE id=? AND state='running'", [id])
            try db.exec(
                "UPDATE jobs SET state='cancelled',finished=? WHERE id=? AND state='queued'", [timeNow(), id])
            result = try job(id)
            result["cancellationPending"] = result["state"] as? String == "running"
        }
        return result
    }

    func administer(_ op: String, _ r: Object) throws -> Object {
        switch op {
        case "drain", "stop":
            try checkKeys(r, ["op"])
            try db.exec("UPDATE config SET drained=1")
            if op == "stop" {
                try db.exec("UPDATE jobs SET cancelled=1 WHERE state='running'")
                try db.exec("UPDATE jobs SET state='cancelled',finished=? WHERE state='queued'", [timeNow()])
            }
        case "resolve":
            try checkKeys(r, ["op", "id", "epoch", "action"])
            let id = try string(r, "id")
            let action = try string(r, "action")
            let row = try job(id)
            guard row["state"] as? String == "held" else { throw Failure("not_held") }
            if action == "retry-after-cleanup" {
                guard let prior = row["attempt"] as? Int, prior < policy.attempts,
                    row["reason"] as? String != "restored",
                    row["recipe"] as? String == "canary" || row["recipe"] as? String == "swift.test"
                else {
                    throw Failure("retry_disallowed")
                }
                try requireQueueSpace(counters())
                guard try db.exec("UPDATE jobs SET state='queued',reason=NULL WHERE id=? AND cancelled=0", [id]) == 1
                else { throw Failure("retry_disallowed") }
            } else if action == "abandon-after-cleanup" {
                try db.exec("UPDATE jobs SET state='abandoned',finished=? WHERE id=?", [timeNow(), id])
            } else {
                throw Failure("confirm_cleanup_first")
            }
            return try job(id)
        case "qualify":
            try checkKeys(r, ["op", "epoch"])
            guard !paths.system || hostReady else { throw Failure("host_not_qualified") }
            guard try counters()["held"] as? Int == 0 else { throw Failure("resolve_held_jobs_first") }
            try db.exec("UPDATE config SET qualified=1")
        case "resume":
            try checkKeys(r, ["op", "epoch"])
            let info = try counters()
            guard blockers(info).filter({ $0 != "drained" }).isEmpty else { throw Failure("not_ready_to_resume") }
            try db.exec("UPDATE config SET drained=0")
        default: throw Failure("unknown_admin_operation")
        }
        return try health(details: false)
    }
}
