import Darwin
import Foundation

public enum StopResult: Equatable, Sendable {
    case stopped
    case stillRunning(ForcePermit)
    case alreadyGone
    case notAllowed
    case needsConfirmation
    case startedAgain(Server)
    case keptByChild(Server)
}

public struct ForcePermit: Equatable, Sendable {
    public let server: Server
}

public enum DatabaseConfirmation: Sendable {
    case notAsked
    case confirmed
}

public struct ServerStopper: Sendable {
    typealias SendSignal = @Sendable (_ pid: Int32, _ signal: Int32) -> Int32

    private let reader: any ProcessReading
    private let scanner: ServerScanner
    private let patience: Duration
    private let restartWatch: Duration
    private let send: SendSignal

    public init(patience: Duration = .seconds(5), restartWatch: Duration = .seconds(2)) {
        self.init(reader: ProcessReader(), patience: patience, restartWatch: restartWatch) { pid, signal in
            kill(pid, signal) == 0 ? 0 : errno
        }
    }

    init(
        reader: any ProcessReading,
        home: String = NSHomeDirectory(),
        user: UInt32 = getuid(),
        patience: Duration,
        restartWatch: Duration,
        send: @escaping SendSignal
    ) {
        self.reader = reader
        self.scanner = ServerScanner(reader: reader, home: home, user: user)
        self.patience = patience
        self.restartWatch = restartWatch
        self.send = send
    }

    @concurrent
    public func stop(_ server: Server, database: DatabaseConfirmation = .notAsked) async -> StopResult {
        guard isSafe(server.id.pid) else { return .notAllowed }
        let before = reader.processes()
        guard let process = current(server) else { return .alreadyGone }
        guard let label = scanner.label(process), label.name == server.name else { return .notAllowed }
        guard !process.listeners.isEmpty else { return .alreadyGone }
        guard scanner.servers(from: before).contains(where: { $0.id == server.id }) else { return .notAllowed }
        if label.kind == .database || server.kind == .database, database != .confirmed { return .needsConfirmation }
        return await end(server, with: SIGTERM, before: before)
    }

    @concurrent
    public func forceStop(_ permit: ForcePermit) async -> StopResult {
        let server = permit.server
        guard isSafe(server.id.pid) else { return .notAllowed }
        let before = reader.processes()
        guard let process = current(server) else { return .alreadyGone }
        guard let label = scanner.label(process), label.name == server.name, label.kind == server.kind else {
            return .notAllowed
        }
        return await end(server, with: SIGKILL, before: before)
    }

    private func end(_ server: Server, with signal: Int32, before: [RunningProcess]) async -> StopResult {
        guard current(server) != nil else { return .alreadyGone }
        switch send(server.id.pid, signal) {
        case 0: break
        case ESRCH: return .alreadyGone
        default: return .notAllowed
        }
        guard await waitUntilGone(server) else { return .stillRunning(ForcePermit(server: server)) }
        return await whoHasThePort(of: server, before: before)
    }

    private func isSafe(_ pid: Int32) -> Bool { pid > 1 && pid != getpid() }

    private func current(_ server: Server) -> RunningProcess? {
        reader.process(server.id.pid).flatMap { $0.identity == server.id ? $0 : nil }
    }

    private func waitUntilGone(_ server: Server) async -> Bool {
        let end = ContinuousClock.now + patience
        while current(server) != nil {
            guard ContinuousClock.now < end, await pause() else { return current(server) == nil }
        }
        return true
    }

    private func whoHasThePort(of server: Server, before: [RunningProcess]) async -> StopResult {
        let old = Set(before.map(\.identity))
        let shown = Set(scanner.servers(from: before).map(\.id))
        let end = ContinuousClock.now + restartWatch
        while true {
            let next = scanner.servers(from: reader.processes()).first { found in
                !shown.contains(found.id) && found.listeners.contains { $0.port == server.port }
            }
            if let next, !old.contains(next.id) { return .startedAgain(next) }
            guard ContinuousClock.now < end, await pause() else { return next.map { .keptByChild($0) } ?? .stopped }
        }
    }

    private func pause() async -> Bool {
        (try? await Task.sleep(for: .milliseconds(50))) != nil
    }
}
