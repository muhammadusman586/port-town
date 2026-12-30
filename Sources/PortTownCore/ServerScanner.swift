import Foundation

public struct ServerScanner: Sendable {
    private let reader: any ProcessReading
    private let home: String
    private let user: UInt32

    public init(
        reader: any ProcessReading = ProcessReader(),
        home: String = NSHomeDirectory(),
        user: UInt32 = getuid()
    ) {
        self.reader = reader
        self.home = home
        self.user = user
    }

    @concurrent
    public func scan() async -> [Server] {
        servers(from: reader.processes())
    }

    func servers(from processes: [RunningProcess]) -> [Server] {
        let own = processes.filter { $0.user == user }
        let parents = Dictionary(own.map { ($0.identity.pid, $0.parent) }) { first, _ in first }
        let listening = own.filter { !$0.listeners.isEmpty }
        let ports = Dictionary(listening.map { ($0.identity.pid, Set($0.listeners)) }) { first, _ in first }
        return
            listening
            .compactMap { process in
                let shared = ancestors(of: process.identity.pid, parents: parents)
                    .reduce(into: Set<Listener>()) { $0.formUnion(ports[$1] ?? []) }
                return server(process, listeners: process.listeners.filter { !shared.contains($0) })
            }
            .sorted { ($0.port, $0.id.pid) < ($1.port, $1.id.pid) }
    }

    private func server(_ process: RunningProcess, listeners: [Listener]) -> Server? {
        guard let port = Self.mainPort(listeners), let label = label(process) else { return nil }
        return Server(
            id: process.identity,
            name: label.name,
            place: label.place,
            kind: label.kind,
            port: port,
            listeners: listeners,
            folder: process.folder
        )
    }

    func label(_ process: RunningProcess) -> (name: String, place: String?, kind: ServerKind)? {
        guard process.user == user, !ProcessRules.isLeftOut(process) else { return nil }
        if let database = ProcessRules.databaseName(process) { return (database, nil, .database) }
        if let project = ProjectFinder(home: home).project(in: process.folder) {
            return (project.name, project.place, .project)
        }
        guard !ProcessRules.needsProject(process, home: home) else { return nil }
        return (ProcessRules.program(process), nil, .tool)
    }

    private func ancestors(of pid: Int32, parents: [Int32: Int32]) -> [Int32] {
        var found: [Int32] = []
        var current = parents[pid]
        while let parent = current, parent > 1, parent != pid, !found.contains(parent) {
            found.append(parent)
            current = parents[parent]
        }
        return found
    }

    static func mainPort(_ listeners: [Listener]) -> UInt16? {
        let helperPorts: Set<UInt16> = [9229, 9230, 24678]
        let ports = listeners.map(\.port).sorted()
        return ports.first { $0 < 49152 && !helperPorts.contains($0) } ?? ports.first
    }
}
