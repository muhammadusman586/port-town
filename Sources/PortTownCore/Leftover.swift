import Foundation

public enum LeftoverKind: String, CaseIterable, Sendable {
    case packages
    case worktree
    case cache
    case temporary

    /// Temporary folders can hold work nobody saved elsewhere, so they are only shown.
    public var canBeCleared: Bool { self != .temporary }
}

public struct Leftover: Identifiable, Hashable, Sendable {
    public let kind: LeftoverKind
    public let name: String
    public let place: String?
    public let path: String
    public let folders: [String]
    public let size: Int64

    public var id: String { kind.rawValue + ":" + path }

    public init(kind: LeftoverKind, name: String, place: String?, path: String, folders: [String], size: Int64) {
        self.kind = kind
        self.name = name
        self.place = place
        self.path = path
        self.folders = folders
        self.size = size
    }
}

public enum ClearResult: Equatable, Sendable {
    case cleared
    case nowInUse
    case failed
}
