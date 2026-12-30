import Darwin
import Foundation

enum NativeRunner {
    static let canaryTests = [
        "sum", "product", "sort", "reverse", "unique", "search",
        "slice", "filter", "parse", "unicode", "utf8", "overflow",
    ]

    private static let fixture = #"""
        func check(_ name: String, _ passed: Bool) {
            guard passed else { fatalError(name) }
            print("PASS " + name)
        }
        let numbers = [3, 1, 2, 1]
        check("sum", numbers.reduce(0, +) == 7)
        check("product", numbers.reduce(1, *) == 6)
        check("sort", numbers.sorted() == [1, 1, 2, 3])
        check("reverse", Array(numbers.reversed()) == [1, 2, 1, 3])
        check("unique", Set(numbers).count == 3)
        check("search", numbers.firstIndex(of: 2) == 2)
        check("slice", Array(numbers.dropFirst(2)) == [2, 1])
        check("filter", numbers.filter { $0.isMultiple(of: 2) } == [2])
        check("parse", Int("ff", radix: 16) == 255)
        check("unicode", "e\u{301}" == "é")
        check("utf8", Array("á".utf8) == [195, 161])
        check("overflow", UInt8.max.addingReportingOverflow(1).overflow)
        """#

    static func run(
        recipe: String, files: [String: Data], expected: [String],
        workspace: URL, timeout: Int, threads: Int,
        cancelled: @escaping () -> Bool
    ) throws -> Object {
        guard (1...86400).contains(timeout), (1...64).contains(threads) else {
            throw Failure("invalid_limits")
        }
        let deadline = ContinuousClock.now + .seconds(timeout)
        let sources: [String: Data]
        switch recipe {
        case "canary" where files.isEmpty && expected == canaryTests:
            sources = ["main.swift": Data(fixture.utf8)]
        case "swift.test" where files["main.swift"] != nil:
            sources = files
        default:
            throw Failure("invalid_recipe_input")
        }

        let names = sources.keys.sorted()
        guard Set(names.map { $0.lowercased() }).count == names.count,
            names.allSatisfy({ name in
                validName(name, length: 96) && name.hasSuffix(".swift") && name.lowercased() != "package.swift"
            })
        else { throw Failure("invalid_source_name") }
        let report = try expectedReport(expected)
        let directory = workspace.appendingPathComponent(UUID().uuidString, isDirectory: true)
        guard mkdir(directory.path, 0o700) == 0 else { throw Failure("workspace_unavailable") }
        do {
            for (name, bytes) in sources {
                try bytes.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting)
            }
            func execute(_ command: String, _ args: [String], _ stage: String) throws -> Data {
                try runChild(
                    command, args, stage: stage, directory: directory,
                    deadline: deadline, cancelled: cancelled)
            }
            let compiler = "/usr/bin/swiftc"
            let version = try execute(compiler, ["--version"], "toolchain")
            guard let toolchain = String(data: version, encoding: .utf8), !toolchain.isEmpty,
                version.count <= 4096
            else { throw Failure("invalid_toolchain") }
            let binary = directory.appendingPathComponent("tests").path
            _ = try execute(
                compiler,
                [
                    "-swift-version", "5", "-module-name", "FarolJob",
                    "-j", String(threads), "-module-cache-path", "modules",
                    "-o", binary,
                ] + names, "compile")
            let bytes = try execute(binary, [], "test")
            guard bytes == report else { throw Failure("test_report_mismatch") }
            try FileManager.default.removeItem(at: directory)
            return [
                "passed": expected, "artifact": bytes.base64EncodedString(),
                "toolchain": toolchain.trimmingCharacters(in: .whitespacesAndNewlines),
            ]
        } catch {
            do { try FileManager.default.removeItem(at: directory) } catch {
                throw Failure("workspace_cleanup_failed")
            }
            throw error as? Failure ?? Failure("workspace_io_failed")
        }
    }

    static func expectedReport(_ names: [String]) throws -> Data {
        guard !names.isEmpty, Set(names).count == names.count, names.allSatisfy({ validName($0) })
        else { throw Failure("invalid_test_names") }
        let bytes = Data(names.map { "PASS \($0)\n" }.joined().utf8)
        guard bytes.count <= 1 << 20 else { throw Failure("report_too_large") }
        return bytes
    }

    static func runChild(
        _ path: String, _ args: [String], stage: String,
        directory: URL, deadline: ContinuousClock.Instant,
        cancelled: () -> Bool, outputLimit: Int = 1 << 20
    ) throws -> Data {
        func checkBudget() throws {
            if cancelled() { throw Failure("cancelled") }
            if ContinuousClock.now >= deadline { throw Failure("timeout") }
        }
        try checkBudget()
        let home = directory.path
        let environment = [
            "PATH=/usr/bin:/bin", "HOME=\(home)", "CFFIXED_USER_HOME=\(home)",
            "TMPDIR=\(home)/", "LANG=C", "CLANG_MODULE_CACHE_PATH=\(home)/modules",
        ]
        var argv = ([path] + args).map { strdup($0) } + [nil]
        var envp = environment.map { strdup($0) } + [nil]
        defer { for value in argv + envp { free(value) } }
        let launchError = Failure("\(stage)_launch_failed")
        guard !argv.dropLast().contains(nil), !envp.dropLast().contains(nil) else { throw launchError }

        var output = [Int32](repeating: 0, count: 2)
        guard pipe(&output) == 0 else { throw launchError }
        defer {
            close(output[0])
            if output[1] >= 0 { close(output[1]) }
        }
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        guard posix_spawn_file_actions_init(&actions) == 0 else { throw launchError }
        defer { posix_spawn_file_actions_destroy(&actions) }
        guard posix_spawnattr_init(&attributes) == 0 else { throw launchError }
        defer { posix_spawnattr_destroy(&attributes) }
        #if compiler(>=6.2)
            if #available(macOS 26, *) {
                guard posix_spawn_file_actions_addchdir(&actions, home) == 0 else { throw launchError }
            } else {
                guard posix_spawn_file_actions_addchdir_np(&actions, home) == 0 else { throw launchError }
            }
        #else
            guard posix_spawn_file_actions_addchdir_np(&actions, home) == 0 else { throw launchError }
        #endif
        guard fcntl(output[0], F_SETFL, O_NONBLOCK) == 0,
            posix_spawn_file_actions_adddup2(&actions, output[1], STDOUT_FILENO) == 0,
            posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0) == 0,
            posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0) == 0,
            posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))
                == 0,
            posix_spawnattr_setpgroup(&attributes, 0) == 0
        else { throw launchError }
        var pid: pid_t = 0
        guard posix_spawn(&pid, path, &actions, &attributes, &argv, &envp) == 0 else { throw launchError }
        close(output[1])
        output[1] = -1
        // Keep the process group's ID reserved until the group has been signalled.
        defer {
            kill(-pid, SIGKILL)
            while waitpid(pid, nil, 0) == -1 && errno == EINTR {}
        }

        var bytes = Data()
        var buffer = [UInt8](repeating: 0, count: 16384)
        var exited = false
        while true {
            try checkBudget()
            let count = read(output[0], &buffer, buffer.count)
            if count > 0 {
                guard bytes.count + count <= outputLimit else { throw Failure("output_too_large") }
                bytes.append(contentsOf: buffer.prefix(count))
                continue
            }
            if count < 0 && errno == EINTR { continue }
            guard count == 0 || errno == EAGAIN else { throw Failure("output_unavailable") }
            if exited {
                guard count == 0 else { throw Failure("unfinished_output") }
                return bytes
            }
            var status = siginfo_t()
            if waitid(P_PID, id_t(pid), &status, WEXITED | WNOHANG | WNOWAIT) != 0 {
                if errno == EINTR { continue }
                throw Failure("wait_failed")
            }
            if status.si_pid == pid {
                guard status.si_code == CLD_EXITED, status.si_status == 0 else {
                    throw Failure("\(stage)_failed")
                }
                exited = true
            } else {
                usleep(20_000)
            }
        }
    }
}
