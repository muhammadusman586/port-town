import Foundation

public struct TownHouse: Identifiable, Hashable, Sendable {
    public let id: UUID
    public internal(set) var name: String
    public internal(set) var place: String?
    public internal(set) var kind: ServerKind
    public internal(set) var port: UInt16
    public internal(set) var folder: String
    public internal(set) var lastSeen: Date
    public internal(set) var server: Server?

    public var isRunning: Bool { server != nil }

    public func hasRunForOverADay(at date: Date) -> Bool {
        server.map { date.timeIntervalSince($0.startedAt) > 24 * 60 * 60 } ?? false
    }

    public func daysRunning(at date: Date) -> Int? {
        guard let server, hasRunForOverADay(at: date) else { return nil }
        return Int(date.timeIntervalSince(server.startedAt) / (24 * 60 * 60))
    }

    init(_ server: Server, seen: Date) {
        id = UUID()
        name = server.name
        place = server.place
        kind = server.kind
        port = server.port
        folder = server.folder
        lastSeen = seen
        self.server = server
    }

    init(_ saved: SavedHouse) {
        id = UUID()
        name = saved.name
        place = saved.place
        kind = saved.kind
        port = saved.port
        folder = saved.folder
        lastSeen = saved.lastSeen
    }

    mutating func welcome(_ server: Server, seen: Date) {
        name = server.name
        place = server.place
        kind = server.kind
        port = server.port
        folder = server.folder
        lastSeen = seen
        self.server = server
    }

    func isSameHome(as other: TownHouse) -> Bool {
        folder == other.folder && kind == other.kind && name == other.name
    }

    func isHome(of server: Server) -> Bool {
        folder == server.folder && kind == server.kind && (kind == .project || name == server.name)
    }
}
