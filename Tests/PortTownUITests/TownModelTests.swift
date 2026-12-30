import Foundation
import SwiftUI
import Testing

@testable import PortTownCore
@testable import PortTownUI

private final class FakeMac: @unchecked Sendable {
    private let lock = NSLock()
    private var servers: [Server]
    private var log: [String] = []
    private var answers: [StopResult] = []
    private var afterStop: [Server]?
    private var canOpen = true
    private var date = Date(timeIntervalSince1970: 60)

    init(_ servers: [Server]) { self.servers = servers }

    var calls: [String] { lock.withLock { log } }
    var now: Date { lock.withLock { date } }

    func run(_ next: [Server]) { lock.withLock { servers = next } }
    func wait(until next: Date) { lock.withLock { date = next } }
    func breakBrowser() { lock.withLock { canOpen = false } }

    func answer(_ result: StopResult..., then next: [Server]? = nil) {
        lock.withLock {
            answers = result
            afterStop = next
        }
    }

    var world: TownWorld {
        TownWorld(
            scan: { self.lock.withLock { self.servers } },
            open: { server in
                self.lock.withLock {
                    self.log.append("open \(server.port)")
                    return self.canOpen
                }
            },
            stop: { self.stop("stop \($0.id.pid) \($1)") },
            force: { self.stop("force \($0.server.id.pid)") }
        )
    }

    private func stop(_ call: String) -> StopResult {
        lock.withLock {
            log.append(call)
            if let afterStop { servers = afterStop }
            return answers.removeFirst()
        }
    }
}

private func server(_ pid: Int32, _ port: UInt16, _ name: String, kind: ServerKind = .project) -> Server {
    Server(
        id: ProcessIdentity(pid: pid, startedAtMicroseconds: UInt64(pid)), name: name, place: nil, kind: kind,
        port: port, listeners: [], folder: "/code/" + name)
}

private let shop = server(1, 3000, "tea-shop")
private let box = server(2, 5173, "recipe-box")
private let postgres = server(3, 5432, "Postgres", kind: .database)

@MainActor
@Suite struct TownModelTests {
    private let mac = FakeMac([shop, box, postgres])
    private let model: TownModel
    private let folder: URL

    init() async {
        folder = FileManager.default.temporaryDirectory.appending(path: "port-town-ui-" + UUID().uuidString)
        model = TownModel(
            world: mac.world, memory: TownMemory(file: folder.appending(path: "town.json"), isGone: { _ in false }),
            now: { [mac] in mac.now })
        await model.refresh()
    }

    private func choose(_ name: String) throws {
        let house = try #require(model.houses.first { $0.name == name })
        if model.selected != house.id { model.click(house.id) }
    }

    private func finish() async throws { await model.jobs[try #require(model.selected)]?.value }

    @Test func housesComeAndGoWithTheScan() async {
        model.panelOpened()
        await model.refresh()
        #expect(model.houses.map(\.name) == ["tea-shop", "recipe-box", "Postgres"])
        mac.run([box, server(4, 8080, "bird-radio")])
        await model.refresh()
        #expect(model.houses.map(\.name) == ["tea-shop", "recipe-box", "Postgres", "bird-radio"])
        #expect(model.houses.map(\.isRunning) == [false, true, false, true])
    }

    @Test func housesMoveOnlyWhileNobodyLooks() async {
        model.panelOpened()
        await model.refresh()
        mac.run([postgres])
        await model.refresh()
        #expect(model.houses.map(\.name) == ["tea-shop", "recipe-box", "Postgres"])
        model.panelClosed()
        await model.refresh()
        #expect(model.houses.map(\.name) == ["Postgres", "tea-shop", "recipe-box"])
    }

    @Test func openUsesTheSelectedServer() throws {
        try choose("recipe-box")
        #expect(model.bar?.actions == [.open, .switchOff])
        model.click(.open)
        #expect(mac.calls == ["open 5173"])
        #expect(model.bar?.message == nil)
    }

    @Test func aBrowserThatDoesNotOpenIsSaid() throws {
        mac.breakBrowser()
        try choose("recipe-box")
        model.click(.open)
        #expect(model.bar?.message == "The browser did not open.")
        #expect(model.bar?.actions == [.open, .switchOff])
    }

    @Test func switchingOffLeavesAGreyHouseThatCanBeForgotten() async throws {
        mac.answer(.stopped, then: [box, postgres])
        try choose("tea-shop")
        model.click(.switchOff)
        #expect(model.bar == HouseBar(status: "Switching off…"))
        try await finish()
        #expect(mac.calls == ["stop 1 notAsked"])
        #expect(model.selectedHouse?.isRunning == false)
        #expect(model.bar == HouseBar(status: "Switched off", actions: [.forget]))
        model.click(.forget)
        try await finish()
        #expect(model.houses.map(\.name) == ["recipe-box", "Postgres"])
        #expect(model.selected == nil)
    }

    @Test func pressingTwiceStopsOnce() async throws {
        mac.answer(.stopped, then: [])
        try choose("tea-shop")
        model.click(.switchOff)
        model.click(.switchOff)
        try await finish()
        #expect(mac.calls == ["stop 1 notAsked"])
    }

    @Test func aDatabaseAsksBeforeAnythingIsSent() async throws {
        try choose("Postgres")
        #expect(model.bar?.actions == [.switchOff])
        model.click(.switchOff)
        #expect(model.bar?.actions == [.cancel, .confirm])
        #expect(mac.calls.isEmpty)
        model.click(.cancel)
        #expect(model.bar == HouseBar(actions: [.switchOff]))
        mac.answer(.stopped, then: [shop, box])
        model.click(.switchOff)
        model.click(.confirm)
        try await finish()
        #expect(mac.calls == ["stop 3 confirmed"])
    }

    @Test func aQuestionIsDroppedWhenTheServerChanges() async throws {
        try choose("Postgres")
        model.click(.switchOff)
        mac.run([shop, box, server(9, 5432, "Postgres", kind: .database)])
        await model.refresh()
        #expect(model.bar == HouseBar(actions: [.switchOff]))
        model.click(.confirm)
        #expect(mac.calls.isEmpty)
    }

    @Test func aQuestionIsDroppedWhenAnotherHouseIsChosen() throws {
        try choose("Postgres")
        model.click(.switchOff)
        try choose("tea-shop")
        try choose("Postgres")
        #expect(model.bar?.isQuestion == false)
    }

    @Test func forceIsASecondChoice() async throws {
        mac.answer(.stillRunning(ForcePermit(server: shop)))
        try choose("tea-shop")
        model.click(.switchOff)
        try await finish()
        #expect(model.bar?.message == "Still running. Force stop may lose work.")
        #expect(model.bar?.actions == [.cancel, .force])
        #expect(mac.calls == ["stop 1 notAsked"])
        mac.answer(.stopped, then: [box, postgres])
        model.click(.force)
        try await finish()
        #expect(mac.calls == ["stop 1 notAsked", "force 1"])
        #expect(model.bar?.status == "Switched off")
    }

    @Test func forceIsGoneOnceTheServerStopsLate() async throws {
        mac.answer(.stillRunning(ForcePermit(server: shop)))
        try choose("tea-shop")
        model.click(.switchOff)
        try await finish()
        mac.run([box, postgres])
        await model.refresh()
        #expect(model.bar == HouseBar(status: "Switched off", actions: [.forget]))
    }

    @Test func forceIsGoneOnceTheServerIsAnotherProcess() async throws {
        mac.answer(.stillRunning(ForcePermit(server: shop)))
        try choose("tea-shop")
        model.click(.switchOff)
        try await finish()
        mac.run([server(9, 3000, "tea-shop"), box, postgres])
        await model.refresh()
        #expect(model.bar == HouseBar(actions: [.open, .switchOff]))
    }

    @Test(arguments: [
        (StopResult.notAllowed, "Not allowed to switch this off."),
        (.startedAgain(shop), "Something started it again."),
        (.keptByChild(shop), "Another process kept it running."),
        (.stopped, "Something started it again."),
        (.alreadyGone, "Something started it again."),
    ])
    func problemsAreSaidInPlainWords(_ result: StopResult, _ words: String) async throws {
        mac.answer(result, then: [server(9, 3000, "tea-shop"), box, postgres])
        try choose("tea-shop")
        model.click(.switchOff)
        try await finish()
        #expect(model.bar?.message == words)
        #expect(model.bar?.actions == [.open, .switchOff])
        #expect(model.selectedHouse?.isRunning == true)
    }

    @Test func aServerThatStopsByItselfIsNotCalledSwitchedOff() async throws {
        try choose("tea-shop")
        mac.run([box, postgres])
        await model.refresh()
        #expect(model.bar == HouseBar(status: "Stopped", actions: [.forget]))
    }

    @Test(arguments: [(-1, nil), (1, "Running for 1 day"), (172_800, "Running for 3 days")] as [(Double, String?)])
    func aLongRunIsShownAfterADay(_ secondsPastADay: Double, _ words: String?) async throws {
        try choose("tea-shop")
        #expect(model.bar == HouseBar(actions: [.open, .switchOff]))
        mac.wait(until: shop.startedAt + 24 * 60 * 60 + secondsPastADay)
        await model.refresh()
        #expect(model.bar == HouseBar(age: words, actions: [.open, .switchOff]))
        try choose("Postgres")
        #expect(model.bar?.actions == [.switchOff])
    }

    @Test func aLongRunIsNotShownBesideAQuestionOrOnADarkHouse() async throws {
        mac.wait(until: postgres.startedAt + 3 * 24 * 60 * 60)
        await model.refresh()
        try choose("Postgres")
        #expect(model.bar?.age == "Running for 3 days")
        model.click(.switchOff)
        #expect(model.bar?.isQuestion == true)
        #expect(model.bar?.age == nil)
        mac.run([shop, box])
        await model.refresh()
        #expect(model.bar == HouseBar(status: "Stopped", actions: [.forget]))
    }

    @Test func aRestartStartsTheCountAgain() async throws {
        let later = Date(timeIntervalSince1970: 5 * 24 * 60 * 60)
        mac.wait(until: later)
        await model.refresh()
        try choose("tea-shop")
        #expect(model.bar?.age == "Running for 4 days")
        let started = UInt64(later.timeIntervalSince1970 * 1_000_000)
        mac.run([
            Server(
                id: ProcessIdentity(pid: 9, startedAtMicroseconds: started), name: shop.name, place: nil,
                kind: .project, port: shop.port, listeners: [], folder: shop.folder), box, postgres,
        ])
        await model.refresh()
        #expect(model.bar == HouseBar(actions: [.open, .switchOff]))
    }

    @Test func resultsAreSpoken() async throws {
        var spoken: [String] = []
        model.announce = { spoken.append($0) }
        mac.answer(.notAllowed)
        try choose("tea-shop")
        model.click(.switchOff)
        try await finish()
        #expect(spoken == ["Switching off…", "Not allowed to switch this off."])
    }

    @Test func arrowsMoveAndStayInTheTown() async {
        mac.run((0..<7).map { server(Int32($0 + 10), UInt16(4000 + $0), "house-\($0)") })
        let town = TownModel(
            world: mac.world, memory: TownMemory(file: folder.appending(path: "arrows.json"), isGone: { _ in false }))
        await town.refresh()
        func after(_ keys: TownKey...) -> String? {
            for key in keys { town.press(key, perRow: 4) }
            return town.selectedHouse?.name
        }
        #expect(after(.right) == "house-0")
        #expect(after(.left) == "house-0")
        #expect(after(.up) == "house-0")
        #expect(after(.right, .right, .right) == "house-3")
        #expect(after(.down) == "house-6")
        #expect(after(.down, .right) == "house-6")
        #expect(after(.up) == "house-2")
    }

    @Test func returnOpensAndNeverSwitchesOff() throws {
        model.press(.right, perRow: 4)
        model.press(.space, perRow: 4)
        #expect(mac.calls.isEmpty)
        model.press(.enter, perRow: 4)
        #expect(mac.calls == ["open 3000"])
        try choose("Postgres")
        model.press(.enter, perRow: 4)
        #expect(mac.calls == ["open 3000"])
        #expect(model.bar?.isQuestion == false)
    }

    @Test func tabReachesTheButtonsAndAQuestionStartsOnCancel() async throws {
        try choose("Postgres")
        model.press(.tab, perRow: 4)
        #expect(model.focusedAction == 0)
        model.press(.enter, perRow: 4)
        #expect(model.bar?.isQuestion == true)
        #expect(model.focusedAction == 0)
        model.press(.enter, perRow: 4)
        #expect(model.bar?.isQuestion == false)
        #expect(mac.calls.isEmpty)
        model.press(.backTab, perRow: 4)
        #expect(model.focusedAction == 0)
        model.press(.tab, perRow: 4)
        #expect(model.focusedAction == nil)
    }

    @Test func escapeCancelsAQuestionThenCloses() throws {
        var closed = 0
        model.close = { closed += 1 }
        try choose("Postgres")
        model.click(.switchOff)
        model.press(.escape, perRow: 4)
        #expect(closed == 0)
        #expect(model.bar?.isQuestion == false)
        model.press(.escape, perRow: 4)
        #expect(closed == 1)
    }

    @Test func closingForgetsTheSelectionButNotAStopInProgress() async throws {
        try choose("Postgres")
        model.click(.switchOff)
        model.panelClosed()
        #expect(model.selected == nil)
        mac.answer(.stillRunning(ForcePermit(server: shop)))
        try choose("tea-shop")
        model.click(.switchOff)
        model.panelClosed()
        try await finish()
        #expect(model.bar?.actions == [.cancel, .force])
        model.panelClosed()
    }

    @Test func forgettingWithKeysMovesToTheNextHouse() async throws {
        mac.run([box, postgres])
        await model.refresh()
        model.press(.right, perRow: 4)
        model.press(.tab, perRow: 4)
        let id = try #require(model.selected)
        model.press(.enter, perRow: 4)
        await model.jobs[id]?.value
        #expect(model.selectedHouse?.name == "recipe-box")
    }
}

@MainActor
@Suite struct TownPanelTests {
    private func height(_ count: Int, bar: HouseBar? = nil, limit: CGFloat = .infinity, name: String = "house")
        -> CGSize
    {
        let houses = (0..<count).map { ToyHouse(name + "-\($0)", UInt16(3000 + $0)) }
        let panel = TownPanel(
            houses: houses, selected: bar.map { _ in houses[0].id }, bar: bar, maxHeight: limit,
            studio: ToyStudio(scale: 1))
        return NSHostingView(rootView: panel.fixedSize()).fittingSize
    }

    @Test func cellsHaveTheHeightTheScrollingCountsOn() {
        #expect(height(1).height == TownPanel.cellHeight + 22)
        #expect(height(12).height == TownPanel.cellHeight * 3 + 42)
    }

    @Test(arguments: [13, 40, 200]) func manyHousesNeverGrowPastTheLimit(_ count: Int) {
        #expect(height(count, limit: 420).height <= 420)
        #expect(height(count, bar: HouseBar(actions: [.open, .switchOff]), limit: 420).height <= 420)
    }

    @Test func longNamesKeepTheWidth() {
        let long = String(repeating: "very-long-", count: 12)
        for bar in [
            HouseBar(actions: [.open, .switchOff]),
            HouseBar(message: "Still running. Force stop may lose work.", actions: [.cancel, .force]),
            HouseBar(status: "Switched off", actions: [.forget]),
            HouseBar(age: "Running for 1000 days", actions: [.open, .switchOff]),
        ] { #expect(height(3, bar: bar, name: long) == height(3, bar: bar)) }
        #expect(height(3, name: long).width == 440)
    }

    @Test func theAgeKeepsTheHeight() {
        let bar = HouseBar(actions: [.open, .switchOff])
        let old = HouseBar(age: "Running for 3 days", actions: [.open, .switchOff])
        #expect(height(5, bar: old) == height(5, bar: bar))
    }

    @Test func theSameNameAlwaysGetsTheSameHouse() {
        #expect(ToyHouse("tea-shop", 3000).design == ToyHouse("tea-shop", 9999, isRunning: false).design)
    }

    @Test func theStudioKeepsOnlyRecentPhotos() async {
        let studio = ToyStudio(scale: 0.25, limit: 6)
        await studio.prepare((0..<20).map { ToyHouse("house-\($0)", 1) }, isDark: false)
        #expect(studio.photoCount <= 6)
        #expect(studio.photoCount > 1)
    }
}
