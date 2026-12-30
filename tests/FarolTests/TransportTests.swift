import Darwin
import XCTest

@testable import Farol

final class TransportTests: XCTestCase {
    private func socketPath() throws -> String {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("farol-" + UUID().uuidString.prefix(12))
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700])
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("rpc").path
    }

    func testPreservesLiveSocketAndReclaimsStaleSocket() throws {
        let path = try socketPath()
        let listener = try Transport.openListener(path: path, mode: 0o600)
        XCTAssertThrowsError(try Transport.openListener(path: path, mode: 0o600))
        close(listener)
        let restarted = try Transport.openListener(path: path, mode: 0o600)
        defer { close(restarted) }
        var info = stat()
        XCTAssertEqual(lstat(path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o600)
    }

    func testPreservesFilesAndSymlinks() throws {
        let path = try socketPath()
        let sentinel = Data("keep".utf8)
        try sentinel.write(to: URL(fileURLWithPath: path))
        let link = path + ".link"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: path)
        for item in [path, link] {
            XCTAssertThrowsError(try Transport.openListener(path: item, mode: 0o600))
        }
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link), path)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), sentinel)
    }

    func testLargeFrameAndHandlerFailureAcrossRealConnections() throws {
        let path = try socketPath()
        let listener = try Transport.openListener(path: path, mode: 0o600)
        defer { close(listener) }
        let served = expectation(description: "both connections closed")
        DispatchQueue.global().async {
            defer { served.fulfill() }
            for _ in 0..<2 {
                var ready = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
                guard poll(&ready, 1, 5000) > 0 else { return XCTFail("no client") }
                let fd = accept(listener, nil, nil)
                guard fd >= 0 else { return XCTFail("accept failed") }
                defer { close(fd) }
                do {
                    try Transport.respond(fd) { uid, request in
                        XCTAssertEqual(uid, geteuid())
                        guard request["echo"] != nil else { throw Failure("missing_echo") }
                        return request
                    }
                } catch {
                    XCTFail("exchange failed: \(error)")
                }
            }
        }
        let text = String(repeating: "á", count: 300_000)
        let echo = try Transport.send(path: path, request: ["echo": text], expectedUID: geteuid())
        XCTAssertEqual(echo["echo"] as? String, text)
        let failure = try Transport.send(path: path, request: [:], expectedUID: geteuid())
        XCTAssertEqual(failure["ok"] as? Bool, false)
        XCTAssertEqual(failure["error"] as? String, "missing_echo")
        wait(for: [served], timeout: 5)
    }
}
