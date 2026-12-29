import Foundation

public enum ServerKind: String, Codable, Sendable {
    case project
    case database
    case tool
}

public struct Server: Identifiable, Hashable, Sendable {
    public let id: ProcessIdentity
    public let name: String
    public let place: String?
    public let kind: ServerKind
    public let port: UInt16
    public let listeners: [Listener]
    public let folder: String

    public var startedAt: Date { id.startedAt }
}
