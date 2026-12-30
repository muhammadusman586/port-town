import Darwin
import Foundation

/// Docker answers plain web requests on a local file, so nothing here touches the network.
struct DockerSocket: Sendable {
    enum Answer: Equatable, Sendable {
        case reply(Int, Data)
        case noReplyInTime
        case notThere
    }

    static let paths = [NSHomeDirectory() + "/.docker/run/docker.sock", "/var/run/docker.sock"]

    var paths = Self.paths

    func ask(_ method: String, _ path: String, patience: TimeInterval) async -> Answer {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                done.resume(returning: answer(method, path, patience: patience))
            }
        }
    }

    private func answer(_ method: String, _ path: String, patience: TimeInterval) -> Answer {
        guard let line = paths.lazy.compactMap(connect).first else { return .notThere }
        defer { close(line) }
        var wait = timeval(tv_sec: Int(patience), tv_usec: Int32(patience.truncatingRemainder(dividingBy: 1) * 1e6))
        setsockopt(line, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        // HTTP/1.0 keeps the answer in one piece and ends it by hanging up.
        let request = Array("\(method) \(path) HTTP/1.0\r\nHost: docker\r\nContent-Length: 0\r\n\r\n".utf8)
        guard send(line, request, request.count, 0) == request.count else { return .notThere }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = recv(line, &buffer, buffer.count, 0)
            if count == 0 { return Self.reply(data) }
            if count > 0 {
                data.append(contentsOf: buffer[..<count])
            } else if errno != EINTR {
                return errno == EAGAIN ? .noReplyInTime : .notThere
            }
        }
    }

    static func reply(_ data: Data) -> Answer {
        guard let gap = data.range(of: Data("\r\n\r\n".utf8)),
            let status = String(decoding: data[..<gap.lowerBound], as: UTF8.self).split(separator: " ").dropFirst()
                .first,
            let code = Int(status)
        else { return .notThere }
        return .reply(code, Data(data[gap.upperBound...]))
    }

    private func connect(_ path: String) -> Int32? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let line = socket(AF_UNIX, SOCK_STREAM, 0)
        guard line >= 0 else { return nil }
        var yes: Int32 = 1
        setsockopt(line, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(line, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if result == 0 { return line }
        close(line)
        return nil
    }
}
