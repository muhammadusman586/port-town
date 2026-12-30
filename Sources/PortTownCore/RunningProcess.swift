import Foundation

public struct ProcessIdentity: Hashable, Sendable {
    public let pid: Int32
    public let startedAtMicroseconds: UInt64
    /// Docker's id for a container. Its pid is 0, which `ServerStopper` never signals.
    public let container: String?

    public init(pid: Int32, startedAtMicroseconds: UInt64, container: String? = nil) {
        self.pid = pid
        self.startedAtMicroseconds = startedAtMicroseconds
        self.container = container
    }

    public var startedAt: Date {
        Date(timeIntervalSince1970: Double(startedAtMicroseconds) / 1_000_000)
    }
}

public struct Listener: Hashable, Sendable {
    public let host: String
    public let port: UInt16

    public init(host: String, port: UInt16) {
        self.host = host
        self.port = port
    }
}

public struct RunningProcess: Hashable, Sendable {
    public let identity: ProcessIdentity
    public let parent: Int32
    public let user: UInt32
    public let name: String
    public let executable: String
    public let folder: String
    public let listeners: [Listener]

    public init(
        identity: ProcessIdentity,
        parent: Int32,
        user: UInt32,
        name: String,
        executable: String,
        folder: String,
        listeners: [Listener]
    ) {
        self.identity = identity
        self.parent = parent
        self.user = user
        self.name = name
        self.executable = executable
        self.folder = folder
        self.listeners = listeners
    }
}
