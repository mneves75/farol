import Foundation

extension Coordinator {
    func capacity() throws {
        let pages = try db.rows("PRAGMA page_count").first?["page_count"] as? Int ?? 0
        let size = try db.rows("PRAGMA page_size").first?["page_size"] as? Int ?? 0
        let free = try db.rows("PRAGMA freelist_count").first?["freelist_count"] as? Int ?? 0
        let pending =
            try db.rows("SELECT COUNT(*) AS n FROM jobs WHERE state IN ('queued','running')").first?["n"] as? Int
            ?? 0
        guard (pages - free) * size + (pending + 1) * 1_100_000 < 224 * 1024 * 1024,
            resourceBlockers(paths, policy: policy).isEmpty
        else { throw Failure("insufficient_capacity") }
    }

    func bundle(_ digest: String) throws -> (Object, Staged) {
        guard let row = try db.rows("SELECT * FROM bundles WHERE digest=?", [digest]).first,
            let bytes = row["contents"] as? Data
        else { throw Failure("unknown_bundle") }
        let staged = try Staged(object(bytes))
        guard staged.digest == digest else { throw Failure("corrupt_bundle") }
        return (row, staged)
    }

    func manageBundle(_ op: String, _ r: Object) throws -> Object {
        if op == "stage" {
            try checkKeys(r, ["op", "epoch", "files"])
            guard let files = r["files"] as? Object else { throw Failure("files_required") }
            let staged = try Staged(files)
            if try db.rows("SELECT 1 FROM bundles WHERE digest=?", [staged.digest]).isEmpty {
                try capacity()
                guard try blockers(counters()).isEmpty else { throw Failure("admission_closed") }
                try db.exec(
                    "INSERT INTO bundles (digest,contents,created) VALUES (?,?,?)",
                    [staged.digest, staged.encoded, timeNow()])
            }
            return ["digest": staged.digest, "files": files.count]
        }
        if op == "expire-results" {
            try checkKeys(r, ["op", "epoch"])
            let expired = try db.exec(
                """
                UPDATE jobs SET receipt=NULL,artifact=NULL,expected=NULL,engine=NULL,
                    reason=state,state='expired'
                WHERE state IN ('succeeded','failed','cancelled','abandoned') AND finished < ?
                """, [timeNow() - 30 * 86400])
            return ["expiredResults": expired]
        }
        if op == "prune" {
            try checkKeys(r, ["op", "epoch"])
            let n = try db.exec(
                """
                DELETE FROM bundles WHERE recipe IS NULL AND created < ?
                AND NOT EXISTS (SELECT 1 FROM jobs WHERE jobs.digest=bundles.digest AND state!='expired')
                """, [timeNow() - 86400])
            return ["removedUnattached": n]
        }
        let digest = try digestValue(r)
        let (row, staged) = try bundle(digest)
        switch op {
        case "inspect":
            try checkKeys(r, ["op", "digest"])
            return [
                "digest": digest, "files": staged.files.mapValues { $0.base64EncodedString() },
                "hashes": staged.files.mapValues(sha256), "recipe": row["recipe"] ?? NSNull(),
            ]
        case "revoke":
            try checkKeys(r, ["op", "epoch", "digest"])
            try db.exec("UPDATE bundles SET recipe=NULL,expected=NULL,engine=NULL WHERE digest=?", [digest])
            try db.exec("UPDATE jobs SET cancelled=1 WHERE state='running' AND digest=?", [digest])
            try db.exec(
                "UPDATE jobs SET state='cancelled',reason='revoked',finished=? WHERE state='queued' AND digest=?",
                [timeNow(), digest])
            return ["revoked": digest]
        default:
            try checkKeys(r, ["op", "epoch", "digest", "recipe", "expected"])
            let recipe = try string(r, "recipe")
            guard recipe != "canary", policy.allows(recipe, system: paths.system),
                let tests = r["expected"] as? [String], tests.count <= 256
            else { throw Failure("invalid_approval") }
            _ = try NativeRunner.expectedReport(tests)
            if recipe == "swift.test" {
                guard staged.files["main.swift"] != nil,
                    staged.files.keys.allSatisfy({ $0.hasSuffix(".swift") && $0.lowercased() != "package.swift" })
                else { throw Failure("invalid_sources") }
            } else {
                try Adapters.validate(recipe: recipe, files: staged.files, expected: tests)
            }
            guard let engine = workerInfo[recipe], now() - lastPoll < 15 else {
                throw Failure("worker_not_ready")
            }
            guard
                try db.rows(
                    "SELECT 1 FROM jobs WHERE digest=? AND state IN ('queued','running','held')", [digest]
                ).isEmpty
            else {
                throw Failure("bundle_in_use")
            }
            try db.exec(
                "UPDATE bundles SET recipe=?,expected=?,engine=? WHERE digest=?",
                [recipe, try json(tests), engine, digest])
            return ["digest": digest, "expected": tests, "recipe": recipe, "engine": engine]
        }
    }

    func submit(_ r: Object) throws -> Object {
        let id = try string(r, "id")
        let recipe = try string(r, "recipe")
        try checkKeys(
            r, recipe == "canary" ? ["op", "epoch", "id", "recipe"] : ["op", "epoch", "id", "recipe", "digest"])
        guard validName(id), !id.hasPrefix("auto-"), policy.allows(recipe, system: paths.system) else {
            throw Failure("invalid_id_or_recipe")
        }
        let digest = recipe == "canary" ? "" : try digestValue(r)
        if let prior = try db.rows("SELECT recipe,digest,imported FROM jobs WHERE id=?", [id]).first {
            guard prior["imported"] as? Int == 0 else { throw Failure("historical_id_requires_reconciliation") }
            guard prior["recipe"] as? String == recipe, prior["digest"] as? String == digest else {
                throw Failure("id_conflict")
            }
            return try job(id)
        }
        let counts = try counters()
        guard blockers(counts).isEmpty else { throw Failure("admission_closed") }
        guard let count = counts["queued"] as? Int, count < policy.maxQueue else { throw Failure("queue_full") }
        try capacity()
        if recipe == "canary" {
            try insertCanary(id)
        } else {
            let (row, _) = try bundle(digest)
            guard row["recipe"] as? String == recipe, let engine = row["engine"] as? String,
                let expected = row["expected"] as? Data
            else { throw Failure("approval_required") }
            try db.exec(
                "INSERT INTO jobs(id,recipe,digest,created,state,engine,expected) VALUES(?,?,?,?,'queued',?,?)",
                [id, recipe, digest, timeNow(), engine, expected])
        }
        return try job(id)
    }

    func insertCanary(_ id: String) throws {
        try db.exec(
            "INSERT INTO jobs(id,recipe,digest,created,state,expected) VALUES(?,'canary','',?,'queued',?)",
            [id, timeNow(), try json(NativeRunner.canaryTests)])
    }

    func workerAction(_ op: String, _ r: Object) throws -> Object {
        if op == "pull" { return try claim(r) }
        let id = try string(r, "id")
        let token = try string(r, "token")
        guard
            let row = try db.rows(
                "SELECT * FROM jobs WHERE id=? AND token=? AND state='running' AND deadline>?",
                [id, token, now()]
            ).first,
            let recipe = row["recipe"] as? String, let started = row["started"] as? Double
        else {
            throw Failure("stale_lease")
        }
        let cancelled = row["cancelled"] as? Int != 0
        let drifted = (try? Policy(url: paths.profile).digest) != policy.digest || (paths.system && !hostReady)
        lastPoll = now()
        let timedOut = now() - started > Double(policy.timeout)
        if op == "pulse" {
            try checkKeys(r, ["op", "id", "token"])
            try db.exec(
                "UPDATE jobs SET deadline=? WHERE id=?",
                [min(started + Double(policy.timeout + 60), now() + 45), id])
            return ["cancel": cancelled || timedOut || drifted]
        }
        try checkKeys(r, ["op", "id", "token", "result"])
        guard let result = r["result"] as? Object else { throw Failure("missing_result") }
        var failure = result["error"] as? String
        if drifted { failure = "profile_drift" }
        if timedOut { failure = "timeout" }
        if cancelled { failure = "cancelled" }
        if let failure {
            let reason = validName(failure, length: 96) ? failure : "worker_failed"
            let state = cancelled ? "cancelled" : "failed"
            try db.exec(
                "UPDATE jobs SET state=?,reason=?,finished=?,token=NULL WHERE id=?",
                [state, reason, timeNow(), id])
            if recipe == "canary" {
                nextCanary = now() + 300
                lastCanary = -.infinity
            }
            return ["state": state]
        }
        guard let expected = row["expected"] as? Data,
            let passed = result["passed"] as? [String], !passed.isEmpty, try json(passed) == expected,
            let payload = result["artifact"] as? String, let bytes = Data(base64Encoded: payload),
            (1...1_048_576).contains(bytes.count),
            let tool = result["toolchain"] as? String, !tool.isEmpty, tool.utf8.count <= 4096
        else { throw Failure("invalid_result") }
        if recipe != "model.local" {
            guard bytes == (try NativeRunner.expectedReport(passed)) else { throw Failure("artifact_mismatch") }
        }
        let engine = try string(row, "engine")
        if policy.optional.contains(recipe), tool != recipe + "@" + engine { throw Failure("adapter_changed") }
        if recipe == "model.local" {
            guard bytes.count <= 65536, let text = String(data: bytes, encoding: .utf8),
                !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw Failure("empty_completion") }
        }
        let receipt: Object = [
            "id": id, "epoch": epoch, "mode": paths.mode, "boot": boot, "recipe": recipe, "digest": row["digest"] ?? "",
            "engine": engine, "toolchain": tool, "profile": policy.digest, "passed": passed,
            "testCount": passed.count,
            "attempt": row["attempt"] ?? 1, "finished": timeNow(), "durationMs": Int((now() - started) * 1000),
            "artifactSHA256": sha256(bytes),
        ]
        try db.exec(
            "UPDATE jobs SET state='succeeded',token=NULL,receipt=?,artifact=?,finished=? WHERE id=?",
            [try json(receipt), bytes, timeNow(), id])
        if recipe == "canary" {
            lastCanary = now()
            canaryTool = engine
            nextCanary = now() + 1800
        }
        return ["state": "succeeded"]
    }

    private func claim(_ r: Object) throws -> Object {
        try checkKeys(r, ["op", "engines", "profile"])
        guard r["profile"] as? String == policy.digest, let engines = r["engines"] as? [String: String],
            engines.count <= 4, engines.values.allSatisfy({ validName($0) })
        else { throw Failure("invalid_worker_profile") }
        workerInfo = engines
        lastPoll = now()
        let counts = try counters()
        guard counts["active"] as? Int == 0, blockers(counts).isEmpty else { return ["idle": true] }
        let proof = now() - lastCanary < 3600 && canaryTool == engines["canary"]
        let pending = try db.rows("SELECT id,recipe FROM jobs WHERE state='queued' ORDER BY rowid")
        if !proof && now() >= nextCanary && engines["canary"] != nil
            && !pending.contains(where: { $0["recipe"] as? String == "canary" })
        {
            guard (try? capacity()) != nil else { return ["idle": true, "reason": "insufficient_capacity"] }
            try insertCanary("auto-\(UUID().uuidString)")
        } else if proof && pending.isEmpty && now() >= nextCanary {
            guard (try? capacity()) != nil else { return ["idle": true, "reason": "insufficient_capacity"] }
            try insertCanary("auto-\(UUID().uuidString)")
        }
        for row in try db.rows("SELECT * FROM jobs WHERE state='queued' ORDER BY rowid") {
            let id = try string(row, "id")
            let recipe = try string(row, "recipe")
            guard let engine = engines[recipe], recipe == "canary" || proof else { continue }
            guard let expected = row["expected"] as? Data,
                let tests = try JSONSerialization.jsonObject(with: expected) as? [String]
            else {
                throw Failure("corrupt_tests")
            }
            var files = Object()
            if recipe != "canary" {
                let (approval, staged) = try bundle(digestValue(row))
                guard approval["recipe"] as? String == recipe, approval["expected"] as? Data == expected,
                    approval["engine"] as? String == engine, row["engine"] as? String == engine
                else {
                    try db.exec(
                        "UPDATE jobs SET state='failed',reason='approval_changed',finished=? WHERE id=?",
                        [timeNow(), id])
                    continue
                }
                files = try object(staged.encoded)
            }
            let token = UUID().uuidString
            try db.exec(
                "UPDATE jobs SET state='running',started=?,attempt=attempt+1,engine=?,token=?,deadline=? WHERE id=?",
                [now(), engine, token, now() + 45, id])
            return [
                "id": id, "token": token, "recipe": recipe, "files": files, "digest": row["digest"] ?? "",
                "expected": tests, "engine": engine,
            ]
        }
        return ["idle": true]
    }
}
