import Darwin
import Foundation

enum Transport {
    private static let maxPayload = 12 * 1024 * 1024

    static func serve(
        path: String, mode: mode_t,
        handler: @escaping (uid_t, Object) throws -> Object
    ) throws -> Never {
        let listener = try openListener(path: path, mode: mode)
        defer { close(listener) }

        let slots = DispatchSemaphore(value: 4)
        while true {
            slots.wait()
            let fd = accept(listener, nil, nil)
            if fd < 0 {
                let code = errno
                slots.signal()
                if code == EINTR || code == ECONNABORTED { continue }
                throw systemError("Accept", code)
            }
            DispatchQueue.global().async {
                defer {
                    close(fd)
                    slots.signal()
                }
                autoreleasepool {
                    // A failed credential check or broken connection ends only this exchange.
                    try? respond(fd, handler: handler)
                }
            }
        }
    }

    static func openListener(path: String, mode: mode_t) throws -> Int32 {
        let address = try endpoint(path, owner: geteuid())
        guard mode == 0o600 || mode == 0o666 else { throw Failure("Invalid socket permissions") }
        try clearStaleSocket(path, address)
        let listener = try openSocket()
        guard withAddress(address, { Darwin.bind(listener, $0, $1) }) == 0,
            chmod(path, mode) == 0, listen(listener, 16) == 0
        else {
            let error = systemError("Listen")
            close(listener)
            throw error
        }
        return listener
    }

    static func respond(_ fd: Int32, handler: (uid_t, Object) throws -> Object) throws {
        let uid = try peerUID(fd)
        let reply: Object
        do {
            reply = try handler(uid, receive(fd, timeout: 10))
        } catch {
            reply = ["ok": false, "error": String(describing: error)]
        }
        try transmit(fd, reply)
    }

    static func send(path: String, request: Object, expectedUID: uid_t) throws -> Object {
        let address = try endpoint(path, owner: expectedUID)
        let fd = try openSocket()
        defer { close(fd) }
        guard withAddress(address, { Darwin.connect(fd, $0, $1) }) == 0 else {
            throw systemError("Connect")
        }
        guard try peerUID(fd) == expectedUID else { throw Failure("Unexpected coordinator UID") }
        try transmit(fd, request)
        return try receive(fd, timeout: request["op"] as? String == "pulse" ? 3 : 60)
    }

    private static func endpoint(_ path: String, owner: uid_t) throws -> sockaddr_un {
        var address = sockaddr_un()
        let bytes = path.utf8
        guard path.hasPrefix("/"), !path.utf8.contains(0),
            bytes.count < MemoryLayout.size(ofValue: address.sun_path)
        else {
            throw Failure("Invalid or too long Unix socket path")
        }
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent()
        try requireDirectory(parent, uid: owner, privateOnly: false)
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return address
    }

    private static func withAddress(
        _ address: sockaddr_un,
        _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32
    ) -> Int32 {
        withUnsafePointer(to: address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(address.sun_len))
            }
        }
    }

    // The coordinator holds its instance lock while checking and binding this path.
    private static func clearStaleSocket(_ path: String, _ address: sockaddr_un) throws {
        var old = stat()
        guard lstat(path, &old) == 0 else {
            if errno == ENOENT { return }
            throw systemError("Inspect socket")
        }
        guard old.st_mode & S_IFMT == S_IFSOCK, old.st_uid == geteuid() else {
            throw Failure("Refusing to replace socket path")
        }
        let probe = try openSocket()
        defer { close(probe) }
        var current = stat()
        guard withAddress(address, { Darwin.connect(probe, $0, $1) }) < 0,
            errno == ECONNREFUSED, lstat(path, &current) == 0,
            current.st_dev == old.st_dev, current.st_ino == old.st_ino,
            unlink(path) == 0
        else { throw Failure("Socket is in use or cannot be replaced") }
    }

    private static func openSocket() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw systemError("Socket") }
        var timeout = timeval(tv_sec: 10, tv_usec: 0)
        guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0,
            setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0
        else {
            let error = systemError("Configure socket")
            close(fd)
            throw error
        }
        return fd
    }

    private static func peerUID(_ fd: Int32) throws -> uid_t {
        var uid: uid_t = 0
        var gid: gid_t = 0
        var enabled: Int32 = 1
        guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0,
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size)) == 0,
            getpeereid(fd, &uid, &gid) == 0
        else { throw systemError("Authenticate peer") }
        return uid
    }

    // Each direction carries one big-endian UInt32 length and one JSON object.
    private static func transmit(_ fd: Int32, _ object: Object) throws {
        guard JSONSerialization.isValidJSONObject(object) else { throw Failure("Invalid JSON object") }
        let payload = try json(object)
        guard payload.count <= maxPayload else { throw Failure("RPC payload too large") }
        var length = UInt32(payload.count).bigEndian
        let deadline = DispatchTime.now() + .seconds(10)
        try withUnsafeBytes(of: &length) { try writeAll(fd, $0, deadline) }
        try payload.withUnsafeBytes { try writeAll(fd, $0, deadline) }
    }

    private static func receive(_ fd: Int32, timeout: Int) throws -> Object {
        let deadline = DispatchTime.now() + .seconds(timeout)
        var length: UInt32 = 0
        try withUnsafeMutableBytes(of: &length) { try readAll(fd, $0, deadline) }
        let count = Int(UInt32(bigEndian: length))
        guard (1...maxPayload).contains(count) else { throw Failure("Invalid RPC length") }
        var payload = Data(count: count)
        try payload.withUnsafeMutableBytes { try readAll(fd, $0, deadline) }
        return try object(payload)
    }

    private static func readAll(
        _ fd: Int32, _ bytes: UnsafeMutableRawBufferPointer,
        _ deadline: DispatchTime
    ) throws {
        var offset = 0
        while offset < bytes.count {
            try waitFor(fd, Int16(POLLIN), deadline)
            let n = recv(fd, bytes.baseAddress!.advanced(by: offset), bytes.count - offset, MSG_DONTWAIT)
            if n < 0 && (errno == EINTR || errno == EAGAIN) { continue }
            guard n > 0 else { throw Failure("Incomplete RPC frame") }
            offset += n
        }
    }

    private static func writeAll(
        _ fd: Int32, _ bytes: UnsafeRawBufferPointer,
        _ deadline: DispatchTime
    ) throws {
        var offset = 0
        while offset < bytes.count {
            try waitFor(fd, Int16(POLLOUT), deadline)
            let n = Darwin.send(fd, bytes.baseAddress!.advanced(by: offset), bytes.count - offset, MSG_DONTWAIT)
            if n < 0 && (errno == EINTR || errno == EAGAIN) { continue }
            guard n > 0 else { throw Failure("RPC write failed") }
            offset += n
        }
    }

    private static func waitFor(_ fd: Int32, _ events: Int16, _ deadline: DispatchTime) throws {
        var descriptor = pollfd(fd: fd, events: events, revents: 0)
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            guard now < deadline.uptimeNanoseconds else { throw Failure("RPC timed out") }
            let ms = (deadline.uptimeNanoseconds - now + 999_999) / 1_000_000
            let result = poll(&descriptor, 1, Int32(ms))
            if result > 0 { return }
            if result < 0 && errno != EINTR { throw systemError("Poll") }
        }
    }

    private static func systemError(_ operation: String, _ code: Int32 = errno) -> Failure {
        Failure("\(operation) failed: \(String(cString: strerror(code)))")
    }
}
