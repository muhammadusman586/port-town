import Foundation
import Testing

@testable import PortTownCore

private final class HandClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date(timeIntervalSince1970: 1_800_000_000)

    var now: Date { lock.withLock { date } }
    func move(days: Double) { lock.withLock { date += days * 24 * 60 * 60 } }
}

private func server(
    _ pid: Int32, _ port: UInt16, in folder: String = "/code/shop", name: String? = nil, kind: ServerKind = .project
) -> Server {
    Server(
        id: ProcessIdentity(pid: pid, startedAtMicroseconds: 1_000_000 + UInt64(pid)),
        name: name ?? (folder as NSString).lastPathComponent, place: nil, kind: kind, port: port,
        listeners: [Listener(host: "127.0.0.1", port: port)], folder: folder)
}

@Suite struct TownMemoryTests {
    private let temporary: TemporaryFolder
    private let file: URL
    private let clock = HandClock()

    init() throws {
        temporary = try TemporaryFolder()
        file = URL(filePath: temporary.path + "/town/town.json")
    }

    private func memory(gone: Set<String> = []) -> TownMemory {
        TownMemory(file: file, now: { [clock] in clock.now }, isGone: { gone.contains($0) })
    }

    @Test func aStoppedServerLeavesADarkHouseInItsPlace() async {
        let memory = memory()
        let before = await memory.update(with: [server(1, 3000), server(2, 4000, in: "/code/blog")])
        let after = await memory.update(with: [server(2, 4000, in: "/code/blog")])
        #expect(after.map(\.id) == before.map(\.id))
        #expect(after.map(\.isRunning) == [false, true])
        #expect(after.map(\.name) == ["shop", "blog"])
    }

    @Test(arguments: [3000, 3005] as [UInt16])
    func aProjectReturnsToItsHouseWithANewPid(_ port: UInt16) async {
        let memory = memory()
        let before = await memory.update(with: [server(1, 3000), server(2, 4000, in: "/code/blog")])
        await memory.update(with: [server(2, 4000, in: "/code/blog")])
        let after = await memory.update(with: [server(2, 4000, in: "/code/blog"), server(9, port)])
        #expect(after.map(\.id) == before.map(\.id))
        #expect(after[0].server?.id.pid == 9)
        #expect(after[0].port == port)
    }

    @Test func aRestartBetweenTwoScansKeepsTheHouse() async {
        let memory = memory()
        let before = await memory.update(with: [server(1, 3000)])
        let after = await memory.update(with: [server(9, 3005)])
        #expect(after.map(\.id) == before.map(\.id))
    }

    @Test func aServerThatMovesToAnotherPortKeepsItsHouse() async {
        let memory = memory()
        let before = await memory.update(with: [server(1, 3000), server(2, 3001)])
        let after = await memory.update(with: [server(1, 3002), server(2, 3000)])
        #expect(after.map(\.id) == before.map(\.id))
        #expect(after.map(\.port) == [3002, 3000])
    }

    @Test func twoServersInOneFolderStayTwoHouses() async {
        let memory = memory()
        let before = await memory.update(with: [server(1, 3000), server(2, 3001)])
        #expect(before.count == 2)
        await memory.update(with: [])
        let second = await memory.update(with: [server(8, 3001)])
        #expect(second.map(\.id) == before.map(\.id))
        #expect(second.map(\.isRunning) == [false, true])
        let both = await memory.update(with: [server(9, 3000), server(8, 3001)])
        #expect(both.map(\.id) == before.map(\.id))
        #expect(both.map { $0.server?.id.pid } == [9, 8])
    }

    @Test func theSamePortWinsOverTheNewestHouse() async {
        let memory = memory()
        let before = await memory.update(with: [server(1, 3000), server(2, 3001)])
        await memory.update(with: [server(2, 3001)])
        clock.move(days: 1)
        await memory.update(with: [])
        let after = await memory.update(with: [server(8, 2999), server(9, 3000)])
        #expect(after.map(\.id) == before.map(\.id))
        #expect(after.map(\.port) == [3000, 2999])
    }

    @Test func aNewPortTakesTheHouseThatStoppedLast() async {
        let memory = memory()
        await memory.update(with: [server(1, 3000), server(2, 3001)])
        clock.move(days: 1)
        await memory.update(with: [server(2, 3001)])
        clock.move(days: 1)
        let after = await memory.update(with: [server(9, 3005)])
        #expect(after.map(\.port) == [3000, 3005])
        #expect(after.map(\.isRunning) == [false, true])
    }

    @Test func otherFoldersAndProgramsNeverShareAHouse() async {
        let memory = memory()
        await memory.update(with: [
            server(1, 3000), server(2, 5037, in: "/", name: "adb", kind: .tool),
            server(3, 27017, in: "/opt/homebrew", name: "MongoDB", kind: .database),
        ])
        let after = await memory.update(with: [
            server(4, 3000, in: "/code/blog"), server(5, 5037, in: "/", name: "ollama", kind: .tool),
            server(6, 27017, in: "/opt/homebrew", name: "Redis", kind: .database),
        ])
        #expect(after.map(\.isRunning) == [false, false, false, true, true, true])
    }

    @Test func aDarkHouseCanBeForgottenButARunningOneCannot() async {
        let memory = memory()
        let all = await memory.update(with: [server(1, 3000), server(2, 4000, in: "/code/blog")])
        #expect(await memory.forget(all[0].id).count == 2)
        await memory.update(with: [server(2, 4000, in: "/code/blog")])
        #expect(await memory.forget(all[0].id).map(\.name) == ["blog"])
        #expect(await self.memory().houses.map(\.name) == ["blog"])
    }

    @Test func forgettingTheLastHouseAfterALaunchIsSaved() async throws {
        await memory().update(with: [server(1, 3000)])
        let next = memory()
        let house = try #require(await next.houses.first)
        #expect(await next.forget(house.id).isEmpty)
        #expect(await memory().houses.isEmpty)
    }

    @Test func aDarkHouseLeavesAfterSevenDays() async {
        let memory = memory()
        await memory.update(with: [server(1, 3000), server(2, 4000, in: "/code/blog")])
        clock.move(days: 6.9)
        #expect(await memory.update(with: [server(2, 4000, in: "/code/blog")]).count == 2)
        clock.move(days: 0.2)
        #expect(await memory.update(with: [server(2, 4000, in: "/code/blog")]).map(\.name) == ["blog"])
        #expect(await self.memory().houses.map(\.name) == ["blog"])
    }

    @Test func aHouseFoundRunningAfterALongTimeKeepsItsPlace() async {
        await memory().update(with: [server(1, 3000), server(2, 4000, in: "/code/blog")])
        clock.move(days: 30)
        let after = await memory().update(with: [server(3, 5000, in: "/code/new"), server(1, 3000)])
        #expect(after.map(\.name) == ["shop", "new"])
    }

    @Test func aClockThatWasAheadDoesNotKeepAHouseForever() async {
        clock.move(days: 400)
        await memory().update(with: [server(1, 3000)])
        clock.move(days: -400)
        let memory = memory()
        #expect(await memory.update(with: []).count == 1)
        clock.move(days: 8)
        #expect(await memory.update(with: []).isEmpty)
    }

    @Test func theTownSurvivesALaunchInTheSameOrder() async {
        await memory().update(with: [server(1, 9000), server(2, 4000, in: "/code/blog")])
        let next = memory()
        #expect(await next.houses.map(\.name) == ["shop", "blog"])
        #expect(await next.houses.allSatisfy { !$0.isRunning })
        #expect(await next.update(with: [server(3, 4000, in: "/code/blog")]).map(\.isRunning) == [false, true])
    }

    @Test func onlySixFieldsAreSaved() async throws {
        var house = server(1, 3000)
        house = Server(
            id: house.id, name: house.name, place: "web", kind: house.kind, port: house.port,
            listeners: house.listeners, folder: house.folder)
        await memory().update(with: [house])
        let saved = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]])
        #expect(Set(saved.flatMap(\.keys)) == ["name", "place", "kind", "port", "folder", "lastSeen"])
    }

    @Test(arguments: ["", "{", "null", "{}", "[{\"name\":\"shop\"}]", "[{\"port\":99999}]", "\u{0}\u{1}"])
    func aDamagedFileIsAnEmptyTown(_ text: String) async throws {
        try temporary.folder("town")
        try temporary.file("town/town.json", text)
        let memory = memory()
        #expect(await memory.houses.isEmpty)
        #expect(await memory.update(with: [server(1, 3000)]).count == 1)
        #expect(await self.memory().houses.count == 1)
    }

    @Test func aHalfWrittenFileIsAnEmptyTown() async throws {
        await memory().update(with: [server(1, 3000), server(2, 3001)])
        let whole = try Data(contentsOf: file)
        for length in stride(from: 0, to: whole.count, by: 7) {
            try whole.prefix(length).write(to: file)
            #expect(await memory().houses.isEmpty)
        }
    }

    @Test func aFailedSaveKeepsTheTownAndTriesAgain() async throws {
        try temporary.file("town")
        let memory = memory()
        #expect(await memory.update(with: [server(1, 3000)]).count == 1)
        try FileManager.default.removeItem(atPath: temporary.path + "/town")
        await memory.update(with: [server(1, 3000)])
        #expect(await self.memory().houses.count == 1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: temporary.path + "/town") == ["town.json"])
    }

    @Test func aQuietTownIsNotSavedOnEveryScan() async throws {
        let memory = memory()
        await memory.update(with: [server(1, 3000)])
        try FileManager.default.removeItem(at: file)
        await memory.update(with: [server(1, 3000)])
        #expect(!FileManager.default.fileExists(atPath: file.path))
        clock.move(days: 0.05)
        await memory.update(with: [server(1, 3000)])
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func runningForOverADay() async throws {
        let house = try #require(await memory().update(with: [server(1, 3000)]).first)
        let started = try #require(house.server?.startedAt)
        #expect(!house.hasRunForOverADay(at: started + 24 * 60 * 60))
        #expect(house.hasRunForOverADay(at: started + 24 * 60 * 60 + 1))
        let dark = try #require(await memory().houses.first)
        #expect(!dark.hasRunForOverADay(at: .distantFuture))
        #expect(dark.daysRunning(at: .distantFuture) == nil)
    }

    @Test(arguments: [(-1, nil), (0, nil), (1, 1), (86_399, 1), (86_400, 2), (172_800, 3)] as [(Double, Int?)])
    func fullDaysAreCounted(_ secondsPastADay: Double, _ days: Int?) async throws {
        let house = try #require(await memory().update(with: [server(1, 3000)]).first)
        let started = try #require(house.server?.startedAt)
        #expect(house.daysRunning(at: started + 24 * 60 * 60 + secondsPastADay) == days)
    }

    @Test func aHouseWhoseFolderIsGoneIsForgotten() async {
        await memory().update(with: [server(1, 3000), server(2, 4000, in: "/code/blog")])
        let after = await memory(gone: ["/code/shop"]).update(with: [])
        #expect(after.map(\.name) == ["blog"])
    }

    @Test func aRunningHouseStaysEvenIfItsFolderIsGone() async {
        #expect(await memory(gone: ["/code/shop"]).update(with: [server(1, 3000)]).count == 1)
    }

    @Test func onlyAMissingFolderIsGone() throws {
        #expect(!TownMemory.folderIsGone(temporary.path))
        #expect(TownMemory.folderIsGone(temporary.path + "/nothing"))
        try temporary.folder("locked/inside")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: temporary.path + "/locked")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: temporary.path + "/locked")
        }
        #expect(!TownMemory.folderIsGone(temporary.path + "/locked/inside"))
    }

    @Test func aTestRunOnRandomPortsLeavesOneHouseForAnHour() async {
        let memory = memory()
        for number in 0..<20 {
            clock.move(days: 0.0001)
            await memory.update(with: [
                server(100, 3000), server(Int32(number), 50000 + UInt16(number), in: "/code/relay"),
                server(Int32(50 + number), 60000 + UInt16(number), in: "/code/relay"),
            ])
        }
        #expect(await memory.update(with: []).map(\.name) == ["shop", "relay"])
        clock.move(days: 0.05)
        #expect(await memory.update(with: []).map(\.name) == ["shop"])
    }

    @Test func runningHousesComeFirstOnlyWhenAsked() async {
        let memory = memory()
        await memory.update(with: [
            server(1, 3000), server(2, 4000, in: "/code/blog"), server(3, 5000, in: "/code/map"),
        ])
        let now = [server(2, 4000, in: "/code/blog"), server(3, 5000, in: "/code/map")]
        #expect(await memory.update(with: now).map(\.name) == ["shop", "blog", "map"])
        #expect(await memory.update(with: now, runningFirst: true).map(\.name) == ["blog", "map", "shop"])
        #expect(await self.memory().houses.map(\.name) == ["blog", "map", "shop"])
    }

    @Test func aRealServerReturnsToItsHouse() async throws {
        let folder = try temporary.folder("tiny-shop")
        try temporary.file("tiny-shop/package.json", "{}")
        let memory = memory()
        func look() async -> [TownHouse] {
            await memory.update(with: await ServerScanner().scan().filter { $0.folder == folder })
        }
        let first = try LiveServer("one", in: folder)
        let house = try #require(await look().first)
        first.close()
        #expect(await look().map(\.isRunning) == [false])
        let second = try LiveServer("one", in: folder)
        let after = await look()
        #expect(after.map(\.id) == [house.id])
        #expect(after.first?.server?.id.pid == second.pid)
        #expect(after.first?.port == second.port)
    }
}
