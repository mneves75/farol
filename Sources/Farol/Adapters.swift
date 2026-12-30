import CryptoKit
import Darwin
import Foundation

enum Adapters {
    private static let config = "/private/var/db/farol/adapters.json"
    private static let assets = "/Library/Farol/Adapters/"
    private static let recipes = ["linux.offline", "model.local"]

    struct Policy {
        let recipe: String
        let values: [String: String]
        let digest: String

        var linux: Bool { recipe == "linux.offline" }
        var tool: String { assets + (linux ? "container" : "llama-completion") }
        var asset: String { assets + (linux ? "kernel" : "model.gguf") }
        var image: String { "localhost/farol/guest@sha256:" + values["imageSHA256", default: ""] }
        var initImage: String { "localhost/farol/init@sha256:" + values["initSHA256", default: ""] }

        init(recipe: String, values: [String: String], uid: uid_t, build: String, now: Date) throws {
            let linux = recipe == "linux.offline"
            let hashes =
                ["toolSHA256", "assetSHA256", "evidenceSHA256"] + (linux ? ["imageSHA256", "initSHA256"] : [])
            guard recipes.contains(recipe),
                Set(values.keys) == Set(hashes + ["workerUID", "osBuild", "expires", "qualified"]),
                uid != 0, values["workerUID"] == String(uid),
                !build.isEmpty, values["osBuild"] == build,
                values["qualified"] == (linux ? "logout-reboot-offline-cleanup" : "offline-pressure-cancel"),
                let expiry = ISO8601DateFormatter().date(from: values["expires"] ?? ""),
                expiry > now, expiry.timeIntervalSince(now) <= 30 * 86400,
                hashes.allSatisfy({
                    values[$0]?.range(of: #"\A[a-f0-9]{64}\z"#, options: .regularExpression) != nil
                })
            else { throw Failure("adapter_unqualified") }
            self.recipe = recipe
            self.values = values
            digest = sha256(try JSONSerialization.data(withJSONObject: [recipe: values], options: .sortedKeys))
        }
    }

    private static func trusted(_ path: String, maxBytes: Int64) throws {
        var current = ""
        var info = stat()
        for part in path.split(separator: "/") {
            current += "/" + part
            let kind = current == path ? S_IFREG : S_IFDIR
            guard lstat(current, &info) == 0, info.st_uid == 0, info.st_mode & 0o022 == 0,
                info.st_mode & S_IFMT == kind
            else { throw Failure("adapter_asset_untrusted") }
        }
        guard info.st_nlink == 1, info.st_size > 0, info.st_size <= maxBytes,
            info.st_mode & 0o6000 == 0
        else { throw Failure("adapter_asset_invalid") }
    }

    private static func policy(_ recipe: String) throws -> Policy {
        guard recipes.contains(recipe), access(config, F_OK) == 0 else { throw Failure("disabled") }
        try trusted(config, maxBytes: 16 * 1024)
        let data = try readRegular(URL(fileURLWithPath: config), limit: 16 * 1024)
        guard let profiles = try JSONSerialization.jsonObject(with: data) as? Object,
            Set(profiles.keys).isSubset(of: recipes),
            let values = profiles[recipe] as? [String: String]
        else { throw Failure("disabled") }
        var build = [CChar](repeating: 0, count: 128)
        var size = build.count
        guard sysctlbyname("kern.osversion", &build, &size, nil, 0) == 0 else { throw Failure("os_unknown") }
        let profile = try Policy(
            recipe: recipe, values: values, uid: geteuid(), build: String(cString: build), now: Date())
        if profile.linux {
            guard #available(macOS 26, *) else { throw Failure("unsupported_guest_os") }
        }
        try trusted(profile.tool, maxBytes: 256 << 20)
        try trusted(profile.asset, maxBytes: profile.linux ? 512 << 20 : 4 << 30)
        let evidence = assets + recipe + ".qualification"
        try trusted(evidence, maxBytes: 64 << 10)
        guard try sha256(readRegular(URL(fileURLWithPath: evidence), limit: 64 << 10)) == values["evidenceSHA256"]
        else { throw Failure("adapter_evidence_changed") }
        guard access(profile.tool, X_OK) == 0, access(profile.asset, R_OK) == 0 else {
            throw Failure("adapter_asset_inaccessible")
        }
        return profile
    }

    static func policyDigest(recipe: String) throws -> String {
        try policy(recipe).digest
    }

    static func capabilities() -> Object {
        var result: Object = [:]
        for recipe in recipes {
            do {
                _ = try policy(recipe)
                result[recipe] = "ready"
            } catch let reason as Failure {
                result[recipe] = String(describing: reason)
            } catch {
                result[recipe] = "invalid_adapter_config"
            }
        }
        return result
    }

    private static func verify(_ path: String, digest: String?, check: () throws -> Void) throws {
        let file = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { try? file.close() }
        var hash = SHA256()
        while let chunk = try file.read(upToCount: 1 << 20), !chunk.isEmpty {
            try check()
            hash.update(data: chunk)
        }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == digest else {
            throw Failure("adapter_digest_mismatch")
        }
    }

    static func validate(recipe: String, files: [String: Data], expected: [String]) throws {
        if recipe == "model.local" {
            guard expected == ["completion.nonempty"], files.count == 1,
                let prompt = files["prompt.txt"], prompt.count <= 1024, !prompt.contains(0),
                let text = String(data: prompt, encoding: .utf8),
                !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw Failure("invalid_prompt") }
        } else {
            guard recipe == "linux.offline", !files.isEmpty, files.count <= 64, expected == expected.sorted(),
                Set(files.keys.map { $0.lowercased() }).count == files.count,
                files.keys.allSatisfy({
                    $0.range(
                        of: #"\A[A-Za-z][A-Za-z0-9_]{0,92}\.py\z"#,
                        options: .regularExpression) != nil
                }),
                files.values.reduce(0, { $0 + $1.count }) <= 4 << 20
            else { throw Failure("invalid_guest_input") }
            _ = try NativeRunner.expectedReport(expected)
        }
    }

    static func guestArguments(_ profile: Policy, input: String, name: String, threads: Int) throws -> [String] {
        guard profile.linux, input.hasPrefix("/"), !input.contains(","), !input.contains("\n")
        else { throw Failure("invalid_guest_mount") }
        return [
            "run", "--name", name, "--progress", "none", "--platform", "linux/arm64",
            "--network", "none", "--no-dns", "--read-only", "--cap-drop", "ALL",
            "--user", "65534:65534", "--cpus", String(threads), "--memory", "1G",
            "--kernel", profile.asset, "--init-image", profile.initImage,
            "--mount", "type=bind,source=\(input),target=/input,readonly",
            "--entrypoint", "/usr/bin/python3", profile.image, "-IB", "/farol-tests.py",
        ]
    }

    static func run(
        recipe: String, files: [String: Data], expected: [String], workspace: URL,
        timeout: Int, threads: Int, pinnedPolicy: String,
        cancelled: @escaping () -> Bool
    ) throws -> Object {
        guard timeout > 0, threads > 0 else { throw Failure("invalid_limits") }
        let deadline = ContinuousClock.now + .seconds(min(timeout, 600))
        let cpus = min(threads, 4)
        func check() throws {
            if cancelled() { throw Failure("cancelled") }
            if ContinuousClock.now >= deadline { throw Failure("timeout") }
        }
        try validate(recipe: recipe, files: files, expected: expected)
        let profile = try policy(recipe)
        guard profile.digest == pinnedPolicy else { throw Failure("adapter_policy_changed") }
        let directory = workspace.appendingPathComponent(UUID().uuidString, isDirectory: true)
        guard mkdir(directory.path, 0o700) == 0 else { throw Failure("workspace_unavailable") }
        do {
            try verify(profile.tool, digest: profile.values["toolSHA256"], check: check)
            try verify(profile.asset, digest: profile.values["assetSHA256"], check: check)
            let input = directory.appendingPathComponent("input")
            guard mkdir(input.path, 0o700) == 0 else { throw Failure("workspace_unavailable") }
            for (name, bytes) in files {
                let url = input.appendingPathComponent(name)
                try bytes.write(to: url, options: .withoutOverwriting)
                guard chmod(url.path, 0o444) == 0 else { throw Failure("workspace_io_failed") }
            }
            func execute(_ args: [String], _ stage: String) throws -> Data {
                try NativeRunner.runChild(
                    profile.tool, args, stage: stage, directory: directory,
                    deadline: deadline, cancelled: cancelled, outputLimit: 64 << 10)
            }
            guard try policyDigest(recipe: recipe) == pinnedPolicy else {
                throw Failure("adapter_policy_changed")
            }
            let output: Data
            if profile.linux {
                guard chmod(input.path, 0o755) == 0 else { throw Failure("workspace_io_failed") }
                let cache = try execute(["image", "inspect", profile.image, profile.initImage], "guest_cache")
                guard let images = try JSONSerialization.jsonObject(with: cache) as? [Object], images.count == 2,
                    let manifest = String(data: cache, encoding: .utf8),
                    ["imageSHA256", "initSHA256"].allSatisfy({
                        manifest.contains("sha256:" + profile.values[$0, default: ""])
                    })
                else { throw Failure("guest_cache_missing") }
                let name = "farol-" + UUID().uuidString.lowercased()
                let args = try guestArguments(profile, input: input.path, name: name, threads: cpus)
                let marker = workspace.appendingPathComponent(".guest-pending")
                try check()
                do { try Data(name.utf8).write(to: marker, options: .withoutOverwriting) } catch {
                    throw Failure("guest_cleanup_pending")
                }
                let run = Result { try execute(args, "guest") }
                do {
                    _ = try NativeRunner.runChild(
                        profile.tool, ["delete", "--force", name], stage: "guest_delete",
                        directory: directory, deadline: .now + .seconds(10), cancelled: { false })
                    try FileManager.default.removeItem(at: marker)
                } catch { throw Failure("guest_cleanup_pending") }
                output = try run.get()
                guard output == (try NativeRunner.expectedReport(expected)) else {
                    throw Failure("test_report_mismatch")
                }
            } else {
                output = try execute(
                    [
                        "--offline", "--model", profile.asset, "--file",
                        input.appendingPathComponent("prompt.txt").path,
                        "--no-conversation", "--no-display-prompt", "--no-escape", "--log-disable",
                        "--no-perf", "--ctx-size", "2048", "--no-context-shift", "--n-predict", "128",
                        "--threads", String(cpus), "--threads-batch", String(cpus), "--gpu-layers", "0",
                        "--temp", "0",
                    ], "model")
                guard let text = String(data: output, encoding: .utf8),
                    !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                else { throw Failure("empty_completion") }
            }
            try check()
            guard try policyDigest(recipe: recipe) == pinnedPolicy else {
                throw Failure("adapter_policy_changed")
            }
            try FileManager.default.removeItem(at: directory)
            return [
                "passed": expected, "artifact": output.base64EncodedString(),
                "toolchain": recipe + "@" + profile.digest,
            ]
        } catch {
            do { try FileManager.default.removeItem(at: directory) } catch {
                throw Failure("workspace_cleanup_failed")
            }
            throw error as? Failure ?? Failure("adapter_io_failed")
        }
    }
}
