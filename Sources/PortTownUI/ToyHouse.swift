import Foundation

public struct ToyHouse: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let place: String?
    public let port: UInt16
    public let isDatabase: Bool
    public let isContainer: Bool
    public var isRunning: Bool

    public init(
        _ name: String, _ port: UInt16, isDatabase: Bool = false, isRunning: Bool = true,
        isContainer: Bool = false, place: String? = nil, id: String? = nil
    ) {
        self.id = id ?? "\(name):\(port)"
        self.place = place
        self.name = name
        self.port = port
        self.isDatabase = isDatabase
        self.isRunning = isRunning
        self.isContainer = isContainer
    }

    var design: [Int] {
        (isDatabase
            ? [pick("dome", from: 4)] : [pick("shape", from: 5), pick("paint", from: 8), pick("door", from: 2)])
            + (isContainer ? [-1] : [])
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

    public static func switchingOff(at time: Double) -> ToyPose {
        guard time > 0 else { return .running }
        let light = time < 0.08 ? 0.35 : time < 0.16 ? 0.8 : max(0, 0.8 - (time - 0.16) / 0.3)
        return ToyPose(light: light, squash: 0.16 * sin(time * 17) * exp(-time * 6))
    }

    public static func switchingOn(at time: Double) -> ToyPose {
        guard time > 0 else { return .stopped }
        let light = time < 0.1 ? 0 : time < 0.18 ? 0.7 : time < 0.26 ? 0.25 : min(1, 0.25 + (time - 0.26) / 0.25)
        return ToyPose(light: light, squash: 0.2 * sin(time * 15) * exp(-time * 5.5))
    }
}
