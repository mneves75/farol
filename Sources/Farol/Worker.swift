import CryptoKit
import Darwin
import Foundation

struct Worker {
    let paths: Paths
    let policy: Policy

    // Pin the compiler version, selected toolchain, host OS and worker binary.
    func fingerprint() throws -> String {
        // Even swiftc --version can leave temporary directories in its home.
        let directory = paths.work.appendingPathComponent(UUID().uuidString, isDirectory: true)
        guard mkdir(directory.path, 0o700) == 0 else { throw Failure("workspace_unavailable") }
        defer { try? FileManager.default.removeItem(at: directory) }
        func capture(_ path: String, _ args: [String]) throws -> Data {
            try NativeRunner.runChild(
                path, args, stage: "worker_probe", directory: directory,
                deadline: .now + .seconds(12), cancelled: { false }, outputLimit: 16384)
        }
        var hash = SHA256()
        hash.update(data: try capture("/usr/bin/swiftc", ["--version"]))
        hash.update(data: try capture("/usr/bin/xcode-select", ["-p"]))
        hash.update(data: try capture("/usr/bin/sw_vers", ["-buildVersion"]))
        guard let exe = Bundle.main.executableURL else { throw Failure("missing_engine") }
        hash.update(data: try readRegular(exe.resolvingSymlinksInPath(), limit: 64 << 20))
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func run(once: Bool) throws -> Object {
        guard geteuid() != 0 else { throw Failure("worker_must_be_unprivileged") }
        if paths.system, try paths.role(for: geteuid()) != .worker { throw Failure("wrong_worker_uid") }
        try requireDirectory(paths.work, uid: geteuid())
        let lock = try Exclusive(paths.work.appendingPathComponent("worker.lock"))
        defer { withExtendedLifetime(lock) {} }
        var engines = [String: String]()
        var refresh = -Double.infinity
        var failures = 0
        repeat {
            guard
                !FileManager.default.fileExists(atPath: paths.work.appendingPathComponent(".guest-pending").path)
            else { throw Failure("guest_cleanup_pending") }
            if ticks() - refresh > 30 {
                engines.removeAll()
                if let native = try? fingerprint() {
                    engines = ["canary": native, "swift.test": native]
                }
                if paths.system {
                    for name in policy.optional { engines[name] = try? Adapters.policyDigest(recipe: name) }
                }
                refresh = ticks()
            }
            let response: Object
            do {
                response = try paths.send(["op": "pull", "engines": engines, "profile": policy.digest])
            } catch {
                if once { throw error }
                failures += 1
                sleep(UInt32(min(15, failures)))
                continue
            }
            failures = 0
            guard response["ok"] as? Bool == true else {
                throw Failure(response["error"] as? String ?? "claim_failed")
            }
            if response["idle"] as? Bool != true {
                let result = try execute(response)
                if once { return result }
            } else if once {
                return response
            } else {
                sleep(2)
            }
        } while true
    }

    func execute(_ claim: Object) throws -> Object {
        let id = try string(claim, "id")
        let token = try string(claim, "token")
        var next = 0.0
        var abort = false
        func cancelled() -> Bool {
            if !abort && ticks() >= next {
                let pulse = try? paths.send(["op": "pulse", "token": token, "id": id])
                abort = pulse?["ok"] as? Bool != true || pulse?["cancel"] as? Bool != false
                next = ticks() + 1
            }
            return abort
        }
        let result: Object
        do {
            let recipe = try string(claim, "recipe")
            let engine = try string(claim, "engine")
            guard policy.allows(recipe, system: paths.system),
                let expected = claim["expected"] as? [String], let raw = claim["files"] as? Object,
                !cancelled()
            else { throw Failure("invalid_or_cancelled") }
            var files = [String: Data]()
            if recipe != "canary" {
                let bundle = try Staged(raw)
                guard bundle.digest == (try digestValue(claim)) else { throw Failure("digest_mismatch") }
                files = bundle.files
            } else if !raw.isEmpty || expected != NativeRunner.canaryTests {
                throw Failure("invalid_canary")
            }
            if recipe == "canary" || recipe == "swift.test" {
                guard try fingerprint() == engine else { throw Failure("toolchain_changed") }
                let report = try NativeRunner.run(
                    recipe: recipe, files: files, expected: expected, workspace: paths.work,
                    timeout: policy.timeout, threads: policy.threads, cancelled: cancelled)
                guard try fingerprint() == engine else { throw Failure("toolchain_changed") }
                result = report
            } else {
                result = try Adapters.run(
                    recipe: recipe, files: files, expected: expected, workspace: paths.work,
                    timeout: policy.timeout, threads: policy.threads, pinnedPolicy: engine, cancelled: cancelled)
            }
        } catch {
            result = ["error": (error as? Failure)?.description ?? "execution_failed"]
        }
        let reply = try paths.send(["op": "finish", "id": id, "token": token, "result": result])
        return reply.merging(["id": id]) { _, v in v }
    }
}
