import XCTest

@testable import Farol

final class RunnerTests: XCTestCase {
    func testZeroExitWithMissingTestFailsAndCleansAttempt() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = ["main.swift": Data(#"print("PASS first")"#.utf8)]
        XCTAssertThrowsError(
            try NativeRunner.run(
                recipe: "swift.test", files: files,
                expected: ["first", "second"], workspace: root,
                timeout: 90, threads: 1, cancelled: { false })
        ) {
            XCTAssertEqual(String(describing: $0), "test_report_mismatch")
        }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    func testRejectsUnsafeInputsBeforeCompiling() {
        for name in ["../other.swift", "Package.swift", "Main.swift", "-option.swift", "script.sh"] {
            let files = ["main.swift": Data(), name: Data()]
            XCTAssertThrowsError(
                try NativeRunner.run(
                    recipe: "swift.test", files: files,
                    expected: ["first"], workspace: FileManager.default.temporaryDirectory,
                    timeout: 10, threads: 1, cancelled: { false })
            ) {
                XCTAssertEqual(String(describing: $0), "invalid_source_name")
            }
        }
        XCTAssertThrowsError(try NativeRunner.expectedReport(["first", "first"]))
        XCTAssertThrowsError(try NativeRunner.expectedReport(["first\nPASS second"]))
    }

    func testChildStopsOnDeadlineOrCancellation() {
        for cancel in [false, true] {
            var checks = 0
            let start = ContinuousClock.now
            XCTAssertThrowsError(
                try NativeRunner.runChild(
                    "/bin/sleep", ["10"], stage: "test",
                    directory: FileManager.default.temporaryDirectory,
                    deadline: start + .milliseconds(150),
                    cancelled: {
                        checks += 1
                        return cancel && checks > 1
                    })
            ) {
                XCTAssertEqual(String(describing: $0), cancel ? "cancelled" : "timeout")
            }
            XCTAssertLessThan(start.duration(to: .now), .seconds(5))
        }
    }
}
