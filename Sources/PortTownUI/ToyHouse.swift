import Foundation

public struct ToyHouse: Identifiable, Hashable, Sendable {
    public let name: String
    public let port: UInt16
    public let isDatabase: Bool
    public var isRunning: Bool

    public var id: String { "\(name):\(port)" }

    public init(_ name: String, _ port: UInt16, isDatabase: Bool = false, isRunning: Bool = true) {
        self.name = name
        self.port = port
        self.isDatabase = isDatabase
        self.isRunning = isRunning
    }

    func pick(_ choice: String, from count: Int) -> Int {
        let mixed = (choice + name).utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        return Int((mixed ^ (mixed >> 29)) % UInt64(count))
    }
}

public struct ToyPose: Hashable, Sendable {
    public var light: Double
    public var squash: Double

    public init(light: Double, squash: Double = 0) {
        self.light = light
        self.squash = squash
    }

    public static let running = ToyPose(light: 1)
    public static let stopped = ToyPose(light: 0)
}
