import AppKit
import CoreGraphics
import Darwin
import Security

enum Desktop {
    private static let app = URL(fileURLWithPath: "/Applications/Open Skydive.app", isDirectory: true)
    private static let directory = URL(fileURLWithPath: "/private/var/db/farol", isDirectory: true)

    // These keys describe console membership and login, not the screen lock.
    private static func localConsole() -> Bool {
        var attributes = SessionAttributeBits()
        guard SessionGetInfo(callerSecuritySession, nil, &attributes) == errSecSuccess,
            attributes.contains(.sessionHasGraphicAccess), !attributes.contains(.sessionIsRemote),
            let session = CGSessionCopyCurrentDictionary() as? Object,
            session[kCGSessionOnConsoleKey as String] as? Bool == true,
            session[kCGSessionLoginDoneKey as String] as? Bool == true,
            session[kCGSessionUserIDKey as String] as? UInt32 == geteuid()
        else { return false }
        let display = CGMainDisplayID()
        return display != kCGNullDirectDisplay && CGDisplayIsActive(display) != 0
            && CGDisplayIsAsleep(display) == 0
    }

    private static func verifyApp() throws -> String {
        let policy = directory.appendingPathComponent("desktop.json")
        var file = stat()
        try requireDirectory(directory, uid: 0, privateOnly: false)
        guard lstat(policy.path, &file) == 0, file.st_uid == 0, file.st_mode & S_IFMT == S_IFREG,
            file.st_mode & 0o022 == 0, file.st_nlink == 1
        else { throw Failure("desktop_policy_unavailable") }
        let config = try object(readRegular(policy, limit: 2048))
        try checkKeys(config, ["operatorUID", "teamID", "bundleID"])
        guard config["operatorUID"] as? String == String(geteuid()),
            let team = config["teamID"] as? String,
            team.range(of: #"\A[A-Z0-9]{10}\z"#, options: .regularExpression) != nil,
            let id = config["bundleID"] as? String, id.utf8.count <= 255,
            id.range(of: #"\A[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+\z"#, options: .regularExpression) != nil
        else { throw Failure("desktop_policy_mismatch") }

        guard lstat(app.path, &file) == 0, file.st_mode & S_IFMT == S_IFDIR else {
            throw Failure("desktop_app_unavailable")
        }
        let rule = """
            anchor apple generic and identifier "\(id)" and certificate leaf[subject.OU] = "\(team)"
            and certificate 1[field.1.2.840.113635.100.6.2.6] exists
            and certificate leaf[field.1.2.840.113635.100.6.1.13] exists
            """
        let flags = SecCSFlags(
            rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate
                | kSecCSRestrictSymlinks
        ).union(.noNetworkAccess)
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
            let requirement,
            SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
            SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
        else { throw Failure("desktop_signature_unverified") }
        return id
    }

    static func guide(_ args: [String]) throws -> Object {
        let attended = args == ["guidance", "--attended"]
        guard args == ["status"] || attended else { throw Failure("wrong_arguments") }
        guard geteuid() != 0, getuid() == geteuid(), isatty(STDIN_FILENO) == 1, isatty(STDOUT_FILENO) == 1,
            tcgetpgrp(STDIN_FILENO) == getpgrp()
        else { throw Failure("interactive_operator_required") }
        var result: Object = [
            "ok": false, "mode": "manual", "lockState": "unknown", "automationAvailable": false,
            "consoleActive": false, "signatureVerified": false,
        ]
        do {
            guard localConsole() else { throw Failure("local_console_required") }
            result["consoleActive"] = true
            let id = try verifyApp()
            result["signatureVerified"] = true
            result["runningAtPath"] = NSRunningApplication.runningApplications(withBundleIdentifier: id)
                .contains { !$0.isTerminated && $0.bundleURL?.path == app.path }
            guard localConsole() else {
                result["consoleActive"] = false
                throw Failure("console_changed")
            }
            result["ok"] = true
            if attended {
                result["handoff"] = [
                    "Stop unless you personally confirm an unlocked dedicated desktop and the intended foreground window.",
                    "Use only the verified local app, an offline guidance session and a synthetic document.",
                    "Keep voice, hosted verification, recording, unattended actions and external bridges disabled.",
                    "Perform each step yourself. Stop on lock, focus loss, display loss, user switch, prompts or cancellation.",
                ]
            }
        } catch {
            if attended { throw error as? Failure ?? Failure("desktop_unverified") }
            result["reason"] = (error as? Failure)?.description ?? "desktop_unverified"
        }
        return result
    }
}
