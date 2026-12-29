import Foundation

public actor TownMemory {
    public static let defaultFile = URL.applicationSupportDirectory.appending(path: "Port Town/town.json")

    public private(set) var houses: [TownHouse]

    private let file: TownFile
    private let forgetAfter: TimeInterval
    private let saveEvery: TimeInterval = 60 * 60
    private let now: @Sendable () -> Date
    private var saved: (houses: [TownHouse], at: Date)

    public init(
        file: URL = TownMemory.defaultFile,
        forgetAfter: TimeInterval = 7 * 24 * 60 * 60,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.file = TownFile(url: file)
        self.forgetAfter = forgetAfter
        self.now = now
        houses = self.file.load()
        saved = (houses, now())
    }

    @discardableResult
    public func update(with servers: [Server]) -> [TownHouse] {
        let date = now()
        houses = settle(servers, at: date).filter { $0.isRunning || date.timeIntervalSince($0.lastSeen) < forgetAfter }
        saveIfNeeded(at: date)
        return houses
    }

    @discardableResult
    public func forget(_ id: TownHouse.ID) -> [TownHouse] {
        houses.removeAll { $0.id == id && !$0.isRunning }
        saveIfNeeded(at: now())
        return houses
    }

    private func settle(_ servers: [Server], at date: Date) -> [TownHouse] {
        var next = houses
        for index in next.indices {
            next[index].server = nil
            next[index].lastSeen = min(next[index].lastSeen, date)
        }
        let before = houses.map { $0.server?.id }
        let newestFirst = next.indices.sorted { (next[$1].lastSeen, $0) < (next[$0].lastSeen, $1) }
        var waiting = servers

        func moveIn(where matches: (Int, Server) -> Bool) {
            waiting.removeAll { server in
                let empty = newestFirst.first { !next[$0].isRunning && matches($0, server) }
                guard let empty else { return false }
                next[empty].welcome(server, seen: date)
                return true
            }
        }

        moveIn { before[$0] == $1.id }
        moveIn { next[$0].isHome(of: $1) && next[$0].port == $1.port }
        moveIn { next[$0].isHome(of: $1) }
        return next + waiting.map { TownHouse($0, seen: date) }
    }

    private func saveIfNeeded(at date: Date) {
        if looksTheSame(saved.houses, houses), abs(date.timeIntervalSince(saved.at)) < saveEvery { return }
        if file.save(houses) { saved = (houses, date) }
    }

    private func looksTheSame(_ first: [TownHouse], _ second: [TownHouse]) -> Bool {
        first.count == second.count
            && zip(first, second).allSatisfy { old, new in
                old.id == new.id && old.name == new.name && old.place == new.place && old.port == new.port
                    && old.isRunning == new.isRunning
            }
    }
}
