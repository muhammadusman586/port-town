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
        return TownWorld(
            scan: { await scanner.scan() },
            open: { opener.open($0) },
            stop: { await stopper.stop($0, database: $1) },
            force: { await stopper.forceStop($0) }
        )
    }
}
