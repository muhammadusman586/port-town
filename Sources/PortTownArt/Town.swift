import CoreGraphics

public struct House: Sendable {
    public enum Kind: Sendable { case project, database }

    public let name: String
    public let port: UInt16
    public let kind: Kind
    public let isRunning: Bool

    public init(_ name: String, _ port: UInt16, kind: Kind = .project, isRunning: Bool = true) {
        self.name = name
        self.port = port
        self.kind = kind
        self.isRunning = isRunning
    }
}

public struct Town: Sendable {
    public var houses: [House]
    public var selected: Int?
    public var isSingleRow: Bool

    public init(_ houses: [House], selected: Int? = nil, isSingleRow: Bool = false) {
        self.houses = houses
        self.selected = selected
        self.isSingleRow = isSingleRow
    }
}

public protocol TownLook: Sendable {
    var name: String { get }
    func size(for town: Town) -> CGSize
    func draw(_ town: Town, on easel: Easel, time: Double)
}
