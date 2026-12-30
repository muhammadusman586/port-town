import Darwin
import Foundation

public protocol ProcessReading: Sendable {
    func processes() -> [RunningProcess]
    func process(_ pid: Int32) -> RunningProcess?
}

public struct ProcessReader: ProcessReading {
    public init() {}

    public func processes() -> [RunningProcess] {
        let user = getuid()
        return pids(of: user).compactMap { pid in
            guard let info = basicInfo(pid), info.pbi_uid == user else { return nil }
            let listeners = listeners(pid)
            return process(pid, info, listeners: listeners, isDetailed: !listeners.isEmpty)
        }
    }

    public func process(_ pid: Int32) -> RunningProcess? {
        guard pid > 0, let info = basicInfo(pid) else { return nil }
        return process(pid, info, listeners: listeners(pid), isDetailed: true)
    }

    /// Every folder and file this user's processes work with: where they are, what they run and what they were given.
    /// An app started from another folder is only recognised by the last two.
    public static let pathsInUse: @Sendable () -> [String] = {
        let reader = ProcessReader()
        return reader.pids(of: getuid()).flatMap { pid in
            let given = reader.arguments(pid).compactMap { $0.firstIndex(of: "/").map($0.suffix(from:)) }
            return [reader.folder(pid), reader.executable(pid)] + given.compactMap { realPath(String($0)) }
        }
        .filter { !$0.isEmpty }
    }

    /// The kernel gives a count, the program's path, some zeros, and then the arguments.
    private func arguments(_ pid: Int32) -> [String] {
        var name = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&name, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var data = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, 3, &data, &size, nil, 0) == 0, size > 4 else { return [] }
        let count = data.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        let words = data[4..<size].drop { $0 != 0 }.drop { $0 == 0 }
        return words.split(separator: 0, maxSplits: max(0, Int(count)), omittingEmptySubsequences: false)
            .prefix(max(0, Int(count))).map { String(decoding: $0, as: UTF8.self) }
    }

    private func process(
        _ pid: Int32, _ info: proc_bsdinfo, listeners: [Listener], isDetailed: Bool
    ) -> RunningProcess {
        RunningProcess(
            identity: ProcessIdentity(
                pid: pid,
                startedAtMicroseconds: info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
            ),
            parent: Int32(bitPattern: info.pbi_ppid),
            user: info.pbi_uid,
            name: name(info),
            executable: isDetailed ? executable(pid) : "",
            folder: isDetailed ? folder(pid) : "",
            listeners: listeners
        )
    }

    private func pids(of user: uid_t) -> [Int32] {
        let stride = MemoryLayout<Int32>.stride
        let needed = proc_listpids(UInt32(PROC_UID_ONLY), user, nil, 0)
        guard needed > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(needed) / stride + 64)
        let used = proc_listpids(UInt32(PROC_UID_ONLY), user, &pids, Int32(pids.count * stride))
        return pids.prefix(max(0, Int(used)) / stride).filter { $0 > 0 }
    }

    private func basicInfo(_ pid: Int32) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return info.pbi_status == UInt32(SZOMB) ? nil : info
    }

    private func name(_ info: proc_bsdinfo) -> String {
        let long = text(info.pbi_name)
        return long.isEmpty ? text(info.pbi_comm) : long
    }

    private func executable(_ pid: Int32) -> String {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return "" }
        return buffer.withUnsafeBytes(text)
    }

    private func folder(_ pid: Int32) -> String {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return "" }
        return text(info.pvi_cdir.vip_path)
    }

    private func listeners(_ pid: Int32) -> [Listener] {
        let stride = MemoryLayout<proc_fdinfo>.stride
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        var files = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 32)
        let used = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &files, Int32(files.count * stride))
        let found = files.prefix(max(0, Int(used)) / stride)
            .filter { $0.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) }
            .flatMap { listeners(pid, file: $0.proc_fd) }
        return Array(Set(found)).sorted { ($0.port, $0.host) < ($1.port, $1.host) }
    }

    private func listeners(_ pid: Int32, file: Int32) -> [Listener] {
        var info = socket_fdinfo()
        let size = Int32(MemoryLayout<socket_fdinfo>.size)
        guard proc_pidfdinfo(pid, file, PROC_PIDFDSOCKETINFO, &info, size) == size,
            info.psi.soi_kind == Int32(SOCKINFO_TCP),
            info.psi.soi_proto.pri_tcp.tcpsi_state == Int32(TSI_S_LISTEN)
        else { return [] }
        let socket = info.psi.soi_proto.pri_tcp.tcpsi_ini
        let port = UInt16(truncatingIfNeeded: socket.insi_lport).byteSwapped
        guard port > 0 else { return [] }
        return [Listener(host: host(socket), port: port)]
    }

    private func host(_ socket: in_sockinfo) -> String {
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        if Int32(socket.insi_vflag) & INI_IPV6 != 0 {
            var address = socket.insi_laddr.ina_6
            inet_ntop(AF_INET6, &address, &buffer, socklen_t(buffer.count))
        } else {
            var address = socket.insi_laddr.ina_46.i46a_addr4
            inet_ntop(AF_INET, &address, &buffer, socklen_t(buffer.count))
        }
        let host = buffer.withUnsafeBytes(text)
        return host == "::" || host == "0.0.0.0" ? "*" : host
    }

    private func text<T>(_ characters: T) -> String {
        withUnsafeBytes(of: characters, text)
    }

    private func text(_ bytes: UnsafeRawBufferPointer) -> String {
        String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
}
