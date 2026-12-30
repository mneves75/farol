import XCTest

@testable import Farol

final class CoordinatorTests: XCTestCase {
    private var paths: Paths!
    private var service: Coordinator!
    private var clock = 100.0
    private let engine = String(repeating: "a", count: 64)

    override func setUpWithError() throws {
        let base = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let profile = base.appendingPathComponent("examples/desired-state.json")
        paths = Paths(rehearsal: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let plan = try configure(paths, profile: profile, approval: nil)
        _ = try configure(paths, profile: profile, approval: string(plan, "planHash"))
        service = try Coordinator(paths: paths, policy: Policy(url: paths.profile))
        service.now = { [unowned self] in self.clock }
    }
    override func tearDownWithError() throws {
        service = nil
        if let dir = paths?.root, FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.removeItem(at: dir)
        }
    }
    @discardableResult private func submit(_ id: String) throws -> Object {
        try service.dispatch(.client, ["op": "submit", "epoch": service.epoch, "id": id, "recipe": "canary"])
    }
    private func claim() throws -> Object {
        try service.dispatch(
            .worker,
            [
                "op": "pull", "profile": service.policy.digest,
                "engines": ["canary": engine, "swift.test": engine],
            ])
    }
    private func finish(_ claim: Object, report: Data) throws -> Object {
        try service.dispatch(
            .worker,
            [
                "op": "finish", "id": try string(claim, "id"), "token": try string(claim, "token"),
                "result": [
                    "passed": NativeRunner.canaryTests, "artifact": report.base64EncodedString(),
                    "toolchain": "fixture",
                ] as Object,
            ])
    }

    func testServiceInvokesRealInventoryCommand() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let response = try liveInventory(at: root.appendingPathComponent("probe.zsh"))
        XCTAssertEqual(response["source"] as? String, "live")
        XCTAssertEqual(response["canApply"] as? Bool, false)
    }

    func testAuthorizationAndStrictFields() throws {
        for role in [Role.client, .observer, .worker] {
            XCTAssertThrowsError(try service.dispatch(role, ["op": "drain"]))
        }
        XCTAssertThrowsError(
            try service.dispatch(.observer, ["op": "stage", "epoch": service.epoch, "files": ["a": "YQ=="]]))
        XCTAssertThrowsError(try service.dispatch(.client, ["op": "pull"]))
        XCTAssertThrowsError(
            try service.dispatch(
                .client,
                ["op": "submit", "epoch": service.epoch, "id": "x", "recipe": "canary", "command": "extra"]))
        XCTAssertThrowsError(
            try service.dispatch(.client, ["op": "submit", "epoch": "old", "id": "x", "recipe": "canary"]))
        XCTAssertThrowsError(try submit("../x"))
        XCTAssertEqual(try service.dispatch(.observer, ["op": "doctor"])["healthy"] as? Bool, false)
    }

    func testFencingAndManualCleanup() throws {
        try submit("replay")
        let first = try claim()
        XCTAssertEqual(try claim()["idle"] as? Bool, true)
        let report = try NativeRunner.expectedReport(NativeRunner.canaryTests)
        clock += 46
        XCTAssertThrowsError(try finish(first, report: report))
        XCTAssertEqual(try claim()["idle"] as? Bool, true)
        XCTAssertEqual(try service.job("replay")["state"] as? String, "held")
        let resolve: Object = [
            "op": "resolve", "epoch": service.epoch, "id": "replay", "action": "retry-after-cleanup",
        ]
        _ = try service.dispatch(.admin, resolve)
        let second = try claim()
        XCTAssertNotEqual(try string(first, "token"), try string(second, "token"))
        XCTAssertThrowsError(try finish(first, report: report))
        XCTAssertThrowsError(try finish(second, report: Data("PASS unrelated\n".utf8)))
        XCTAssertEqual(try finish(second, report: report)["state"] as? String, "succeeded")
        XCTAssertThrowsError(try finish(second, report: report))
        XCTAssertEqual(try submit("replay")["attempt"] as? Int, 2)
    }

    func testRetryCannotOverfillQueueAfterRestart() throws {
        try submit("held")
        _ = try claim()
        let limit = service.policy.maxQueue
        for index in 0..<limit { try submit("queued-\(index)") }
        service = try Coordinator(paths: paths, policy: service.policy)
        let retry: Object = [
            "op": "resolve", "epoch": service.epoch, "id": "held", "action": "retry-after-cleanup",
        ]
        for _ in 1...2 { // A repeated operator request must leave the held job intact.
            XCTAssertThrowsError(try service.dispatch(.admin, retry)) {
                XCTAssertEqual(($0 as? Failure)?.description, "queue_full")
            }
            XCTAssertEqual(try service.job("held")["state"] as? String, "held")
            XCTAssertEqual(try service.counters()["queued"] as? Int, limit)
        }
        _ = try service.dispatch(.client, ["op": "cancel", "epoch": service.epoch, "id": "queued-0"])
        XCTAssertEqual(try service.dispatch(.admin, retry)["state"] as? String, "queued")
        XCTAssertEqual(try service.counters()["queued"] as? Int, limit)
    }

    func testRestartAndStop() throws {
        try submit("one")
        try submit("two")
        _ = try claim()
        let other = try Coordinator(paths: paths, policy: service.policy)
        XCTAssertEqual(try other.job("one")["state"] as? String, "held")
        _ = try other.dispatch(.admin, ["op": "stop"])
        XCTAssertEqual(try other.job("two")["state"] as? String, "cancelled")
        XCTAssertThrowsError(try other.dispatch(.admin, ["op": "resume", "epoch": other.epoch]))
    }

    func testRestoreDisarmsCredentialsAndHolds() throws {
        try submit("one")
        _ = try claim()
        try service.db.exec(
            "INSERT INTO bundles(digest,contents,created,recipe) VALUES('x',?,1,'swift.test')", [Data([1])])
        XCTAssertThrowsError(try Coordinator.isolateRestore(service.db, policy: service.policy, mode: "system"))
        try Coordinator.isolateRestore(service.db, policy: service.policy, mode: paths.mode)
        let other = try Coordinator(paths: paths, policy: service.policy)
        XCTAssertNotEqual(other.epoch, service.epoch)
        XCTAssertEqual(try other.job("one")["state"] as? String, "held")
        XCTAssertEqual(try other.counters()["qualified"] as? Int, 0)
        XCTAssertTrue(try other.db.rows("SELECT recipe FROM bundles")[0]["recipe"] is NSNull)
        XCTAssertThrowsError(
            try other.dispatch(
                .admin, ["op": "resolve", "epoch": other.epoch, "id": "one", "action": "retry-after-cleanup"]))
    }

    func testHashCollisionGuardsAndDiskFloor() throws {
        let first = try Staged(["x": "YQ==", "y": "Yg=="])
        XCTAssertEqual(first.digest, try Staged(["y": "Yg==", "x": "YQ=="]).digest)
        XCTAssertNotEqual(first.digest, try Staged(["y": "Yg==", "x": "Yg=="]).digest)
        XCTAssertThrowsError(try Staged(["data": "YQ==", "Data": "Yg=="]))
        XCTAssertThrowsError(try Staged(["../x": "YQ=="]))
        var data = try object(service.policy.canonical)
        var limits = try XCTUnwrap(data["limits"] as? Object)
        limits["reserveGiB"] = 65000
        data["limits"] = limits
        XCTAssertTrue(try resourceBlockers(paths, policy: Policy(data: json(data))).contains("disk_reserve"))
        data["unexpected"] = "script"
        XCTAssertThrowsError(try Policy(data: json(data)))
    }

    func testResultExpiryKeepsRequestIdentity() throws {
        try submit("old")
        _ = try finish(claim(), report: NativeRunner.expectedReport(NativeRunner.canaryTests))
        let expire: Object = ["op": "expire-results", "epoch": service.epoch]
        XCTAssertThrowsError(try service.dispatch(.client, expire))
        XCTAssertEqual(try service.dispatch(.admin, expire)["expiredResults"] as? Int, 0)
        try service.db.exec("UPDATE jobs SET finished=1 WHERE id='old'")
        XCTAssertEqual(try service.dispatch(.admin, expire)["expiredResults"] as? Int, 1)
        XCTAssertEqual(try submit("old")["state"] as? String, "expired")
        XCTAssertThrowsError(try service.dispatch(.client, ["op": "artifact", "id": "old"]))
        XCTAssertEqual(try service.counters()["queued"] as? Int, 0)
    }

    func testActiveCancellationAndArtifactIntegrity() throws {
        try submit("cancel")
        let attempt = try claim()
        _ = try service.dispatch(.client, ["op": "cancel", "id": "cancel", "epoch": service.epoch])
        let report = try NativeRunner.expectedReport(NativeRunner.canaryTests)
        XCTAssertEqual(try finish(attempt, report: report)["state"] as? String, "cancelled")
        try submit("good")
        _ = try finish(claim(), report: report)
        let get: Object = ["op": "artifact", "id": "good"]
        XCTAssertEqual(try service.dispatch(.client, get)["artifact"] as? String, report.base64EncodedString())
        try service.db.exec("UPDATE jobs SET artifact=? WHERE id='good'", [Data([42])])
        XCTAssertThrowsError(try service.dispatch(.client, get))
    }
}
