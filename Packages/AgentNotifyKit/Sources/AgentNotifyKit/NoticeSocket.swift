import Darwin
import Foundation

public enum NoticeSocket {
    static let limit = 64 * 1024

    public static func send(_ request: NoticeRequest, to url: URL = Paths.socket) throws {
        let fd = try connect(to: url)
        defer { close(fd) }
        let data = try JSONEncoder().encode(request)
        try data.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = write(fd, bytes.baseAddress! + sent, bytes.count - sent)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw posixError() }
                sent += count
            }
        }
        shutdown(fd, SHUT_WR)
        var reply: UInt8 = 0
        guard read(fd, &reply, 1) == 1 else { throw POSIXError(.ECONNRESET) }
    }

    static func connect(to url: URL) throws -> Int32 {
        let fd = try makeSocket()
        let status = try withAddress(url) { Darwin.connect(fd, $0, $1) }
        guard status == 0 else {
            let error = posixError()
            close(fd)
            throw error
        }
        return fd
    }

    static func makeSocket() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw posixError() }
        configure(fd)
        return fd
    }

    static func configure(_ fd: Int32) {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        let size = socklen_t(MemoryLayout<timeval>.size)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, size)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, size)
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
    }

    static func withAddress<T>(_ url: URL, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) throws -> T {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array(url.path.utf8) + [0]
        guard path.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    static func posixError() -> POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
}

public final class NoticeServer {
    public enum StartError: Error { case alreadyRunning }

    private let source: DispatchSourceRead
    private let url: URL

    public init(url: URL = Paths.socket, handler: @escaping @Sendable (NoticeRequest) -> Void) throws {
        if let fd = try? NoticeSocket.connect(to: url) {
            close(fd)
            throw StartError.alreadyRunning
        }
        unlink(url.path)
        let listener = try NoticeSocket.makeSocket()
        guard try NoticeSocket.withAddress(url, { bind(listener, $0, $1) }) == 0,
              chmod(url.path, 0o600) == 0, listen(listener, 32) == 0 else {
            let error = NoticeSocket.posixError()
            close(listener)
            throw error
        }
        self.url = url
        let queue = DispatchQueue(label: "agent-notify.socket", attributes: .concurrent)
        source = DispatchSource.makeReadSource(fileDescriptor: listener, queue: queue)
        source.setEventHandler {
            let client = accept(listener, nil, nil)
            guard client >= 0 else { return }
            queue.async {
                defer { close(client) }
                NoticeSocket.configure(client)
                guard let request = Self.readRequest(client) else { return }
                handler(request)
                var reply: UInt8 = 1
                _ = write(client, &reply, 1)
            }
        }
        source.setCancelHandler { close(listener) }
        source.resume()
    }

    public func stop() {
        source.cancel()
        unlink(url.path)
    }

    private static func readRequest(_ fd: Int32) -> NoticeRequest? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while data.count <= NoticeSocket.limit {
            let count = read(fd, &buffer, buffer.count)
            if count < 0 && errno == EINTR { continue }
            guard count >= 0 else { return nil }
            if count == 0 { return try? JSONDecoder().decode(NoticeRequest.self, from: data) }
            data.append(contentsOf: buffer[..<count])
        }
        return nil
    }
}
