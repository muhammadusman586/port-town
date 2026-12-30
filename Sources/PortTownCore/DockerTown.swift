import Foundation

/// Finds and stops containers. It only ever talks about one container by its id, never about Docker itself.
public actor DockerTown {
    typealias Ask = @Sendable (_ method: String, _ path: String, _ patience: TimeInterval) async -> DockerSocket.Answer

    private let ask: Ask
    private let patience: TimeInterval
    private var last: [Server] = []

    public init(patience: TimeInterval = 10) {
        let socket = DockerSocket()
        self.init(patience: patience) { await socket.ask($0, $1, patience: $2) }
    }

    init(patience: TimeInterval = 10, ask: @escaping Ask) {
        self.patience = patience
        self.ask = ask
    }

    public func scan() async -> [Server] {
        switch await ask("GET", "/containers/json", 2) {
        case .reply(200, let data):
            var found: [Server] = []
            for container in Self.containers(in: data) {
                guard !container.openPorts.isEmpty, let date = await startDate(of: container.id) else { continue }
                if let server = container.server(startedAt: date) { found.append(server) }
            }
            last = found
        case .noReplyInTime: break  // Docker is busy, not gone. The houses keep their lights.
        case .reply, .notThere: last = []
        }
        return last
    }

    public func stop(_ server: Server, database: DatabaseConfirmation = .notAsked) async -> StopResult {
        guard let id = server.id.container else { return .notAllowed }
        if server.kind == .database, database != .confirmed { return .needsConfirmation }
        // Without t=-1 Docker would force it by itself after a while. Force is for the user to choose.
        return switch await ask("POST", "/containers/\(id)/stop?t=-1", patience) {
        case .reply(204, _): .stopped
        case .reply(304, _), .reply(404, _): .alreadyGone
        case .noReplyInTime: .stillRunning(ForcePermit(server: server))
        case .reply, .notThere: .notAllowed
        }
    }

    public func forceStop(_ permit: ForcePermit) async -> StopResult {
        guard let id = permit.server.id.container else { return .notAllowed }
        return switch await ask("POST", "/containers/\(id)/kill", patience) {
        case .reply(204, _): .stopped
        case .reply(404, _), .reply(409, _): .alreadyGone
        case .noReplyInTime: .stillRunning(permit)
        case .reply, .notThere: .notAllowed
        }
    }

    private func startDate(of id: String) async -> Date? {
        // swift-format-ignore: AlwaysUseLowerCamelCase
        struct Details: Decodable {
            struct State: Decodable { let StartedAt: String }
            let State: State
        }
        guard case .reply(200, let data) = await ask("GET", "/containers/\(id)/json", 2),
            let details = try? JSONDecoder().decode(Details.self, from: data)
        else { return nil }
        return try? Date(details.State.StartedAt.prefix(19) + "Z", strategy: .iso8601)
    }

    static func containers(in data: Data) -> [Container] {
        (try? JSONDecoder().decode([Container].self, from: data)) ?? []
    }
}

// swift-format-ignore: AlwaysUseLowerCamelCase
struct Container: Decodable {
    struct Port: Decodable {
        let IP: String?
        let PrivatePort: UInt16
        let PublicPort: UInt16?
        let `Type`: String
    }

    let Id: String
    let Names: [String]?
    let Ports: [Port]?
    let Labels: [String: String]?

    /// Ports inside the container. Image names mislead: mongo-express is a web page, not a database.
    private static let databasePorts: Set<UInt16> = [
        1433, 1521, 2379, 3306, 5432, 5984, 6333, 6379, 7687, 7700, 8086, 8108, 8123, 9042, 9200, 11211, 26257, 27017,
    ]

    var id: String { Id }
    var openPorts: [Port] { (Ports ?? []).filter { $0.PublicPort != nil && $0.Type == "tcp" } }

    func server(startedAt date: Date) -> Server? {
        let found = openPorts.map { port in
            Listener(host: ["0.0.0.0", "::"].contains(port.IP) ? "*" : port.IP ?? "*", port: port.PublicPort!)
        }
        let listeners = Array(Set(found)).sorted { ($0.port, $0.host) < ($1.port, $1.host) }
        guard let port = ServerScanner.mainPort(listeners) else { return nil }
        let name = Names?.first.map { String($0.drop { $0 == "/" }) } ?? String(Id.prefix(12))
        let project = Labels?["com.docker.compose.project"]
        return Server(
            id: ProcessIdentity(
                pid: 0, startedAtMicroseconds: UInt64(max(0, date.timeIntervalSince1970) * 1_000_000), container: Id),
            name: project ?? name,
            place: project == nil ? nil : Labels?["com.docker.compose.service"],
            kind: openPorts.contains { Self.databasePorts.contains($0.PrivatePort) } ? .database : .project,
            port: port,
            listeners: listeners,
            folder: Labels?["com.docker.compose.project.working_dir"] ?? "",
            container: name
        )
    }
}
