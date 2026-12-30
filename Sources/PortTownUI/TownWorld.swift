import PortTownCore

public struct TownWorld: Sendable {
    let scan: @Sendable () async -> [Server]
    let open: @Sendable (Server) -> Bool
    let stop: @Sendable (Server, DatabaseConfirmation) async -> StopResult
    let force: @Sendable (ForcePermit) async -> StopResult

    public init(
        scan: @escaping @Sendable () async -> [Server],
        open: @escaping @Sendable (Server) -> Bool,
        stop: @escaping @Sendable (Server, DatabaseConfirmation) async -> StopResult,
        force: @escaping @Sendable (ForcePermit) async -> StopResult
    ) {
        self.scan = scan
        self.open = open
        self.stop = stop
        self.force = force
    }

    public static var thisMac: TownWorld {
        let scanner = ServerScanner()
        let opener = ServerOpener()
        let stopper = ServerStopper()
        let docker = DockerTown()
        return TownWorld(
            scan: {
                async let containers = docker.scan()
                return await (scanner.scan() + containers).sorted { $0.port < $1.port }
            },
            open: { opener.open($0) },
            stop: { server, database in
                guard server.container == nil else { return await docker.stop(server, database: database) }
                return await stopper.stop(server, database: database)
            },
            force: { permit in
                guard permit.server.container == nil else { return await docker.forceStop(permit) }
                return await stopper.forceStop(permit)
            }
        )
    }
}
