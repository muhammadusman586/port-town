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
        guard let port = mainPort(listeners), !ProcessRules.isLeftOut(process) else { return nil }
        let database = ProcessRules.databaseName(process)
        let project = database == nil ? ProjectFinder(home: home).project(in: process.folder) : nil
        if database == nil, project == nil, ProcessRules.needsProject(process, home: home) { return nil }
        return Server(
            id: process.identity,
            name: database ?? project?.name ?? ProcessRules.program(process),
            place: project?.place,
            kind: database != nil ? .database : project != nil ? .project : .tool,
            port: port,
            listeners: listeners,
            folder: process.folder
        )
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

    private func mainPort(_ listeners: [Listener]) -> UInt16? {
        let helperPorts: Set<UInt16> = [9229, 9230, 24678]
        let ports = listeners.map(\.port).sorted()
        return ports.first { $0 < 49152 && !helperPorts.contains($0) } ?? ports.first
    }
}
