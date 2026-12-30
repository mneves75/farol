import XCTest

@testable import Farol

final class AdapterTests: XCTestCase {
    private var guest: [String: String] {
        let hash = String(repeating: "a", count: 64)
        return [
            "workerUID": "502", "osBuild": "26C91", "expires": "2027-01-02T00:00:00Z",
            "qualified": "logout-reboot-offline-cleanup", "evidenceSHA256": hash, "toolSHA256": hash,
            "assetSHA256": hash, "imageSHA256": hash, "initSHA256": hash,
        ]
    }

    private func policy(_ values: [String: String]) throws -> Adapters.Policy {
        try Adapters.Policy(
            recipe: "linux.offline", values: values, uid: 502, build: "26C91",
            now: Date(timeIntervalSince1970: 1_798_761_600))
    }

    func testQualificationRejectsDriftAndBindsImage() throws {
        let original = try policy(guest)
        for (key, value) in [
            ("osBuild", "26C62"), ("workerUID", "0"), ("qualified", "true"),
            ("expires", "2026-12-01T00:00:00Z"), ("imageSHA256", "latest"),
            ("network", "default"), ("expires", "2040-01-01T00:00:00Z"),
        ] {
            var modified = guest
            modified[key] = value
            XCTAssertThrowsError(try policy(modified))
        }
        var replacement = guest
        replacement["imageSHA256"] = String(repeating: "b", count: 64)
        XCTAssertNotEqual(try policy(replacement).digest, original.digest)
    }

    func testGuestInvocationExposesOnlyReadOnlyInput() throws {
        let profile = try policy(guest)
        let args = try Adapters.guestArguments(profile, input: "/data/input", name: "farol-fixture", threads: 2)
        let pairs = Array(zip(args, args.dropFirst()))
        for (flag, value) in [
            ("--network", "none"), ("--platform", "linux/arm64"),
            ("--mount", "type=bind,source=/data/input,target=/input,readonly"),
            ("--init-image", profile.initImage),
        ] {
            XCTAssertEqual(pairs.filter { $0.0 == flag }.map { $0.1 }, [value])
        }
        XCTAssertTrue(args.contains(profile.image))
        XCTAssertTrue(args.contains("--read-only"))
        XCTAssertTrue(Set(args).isDisjoint(with: ["--ssh", "--publish-socket", "--env", "--volume"]))
        XCTAssertThrowsError(
            try Adapters.guestArguments(profile, input: "/data,target=/host", name: "x", threads: 1))
    }

    func testClosedInputContracts() throws {
        let expected = ["completion.nonempty"]
        try Adapters.validate(
            recipe: "model.local", files: ["prompt.txt": Data("Valid".utf8)], expected: expected)
        for data in [Data(), Data([0]), Data([255]), Data(repeating: 65, count: 1025)] {
            XCTAssertThrowsError(
                try Adapters.validate(recipe: "model.local", files: ["prompt.txt": data], expected: expected))
        }
        XCTAssertThrowsError(
            try Adapters.validate(recipe: "model.local", files: ["endpoint": Data("x".utf8)], expected: expected))
        try Adapters.validate(
            recipe: "linux.offline", files: ["test_canary.py": Data()], expected: ["test_canary.Canary.test_sum"])
        XCTAssertThrowsError(
            try Adapters.validate(
                recipe: "linux.offline", files: ["test_canary.py": Data()], expected: ["b", "a"]))
        for name in ["../run.py", "entrypoint", "run.sh", "--network.py"] {
            XCTAssertThrowsError(
                try Adapters.validate(recipe: "linux.offline", files: [name: Data()], expected: ["a"]))
        }
    }
}
