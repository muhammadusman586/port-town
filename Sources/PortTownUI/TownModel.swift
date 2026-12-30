import Foundation
import Observation
import PortTownCore

public enum TownKey: Sendable {
    case left, right, up, down, enter, space, tab, backTab, escape
}

@MainActor
@Observable
public final class TownModel {
    public private(set) var houses: [TownHouse] = []
    public private(set) var selected: TownHouse.ID?
    public private(set) var hasLooked = false
    public private(set) var isUsingKeys = false
    public private(set) var focusedAction: Int?

    @ObservationIgnored public var close: () -> Void = {}
    @ObservationIgnored public var announce: (String) -> Void = { _ in }
    @ObservationIgnored public var housesChanged: () -> Void = {}

    private var steps: [TownHouse.ID: HouseStep] = [:]
    private var days: [TownHouse.ID: Int] = [:]
    @ObservationIgnored private(set) var jobs: [TownHouse.ID: Task<Void, Never>] = [:]
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private var isOpen = false
    /// Houses change places only while nobody is looking, or just as the panel opens.
    @ObservationIgnored private var mayReorder = true
    private let world: TownWorld
    private let memory: TownMemory
    private let now: () -> Date

    public init(world: TownWorld, memory: TownMemory, now: @escaping () -> Date = { Date() }) {
        self.world = world
        self.memory = memory
        self.now = now
    }

    public var selectedHouse: TownHouse? { houses.first { $0.id == selected } }
    public var bar: HouseBar? { selectedHouse.map { HouseBar($0, step: steps[$0.id], days: days[$0.id]) } }

    public func panelOpened() {
        isOpen = true
        startWatching()
    }

    public func panelClosed() {
        isOpen = false
        mayReorder = true
        leaveSelected()
        if let selected, steps[selected]?.isBusy != true { self.selected = nil }
        isUsingKeys = false
        focusedAction = nil
        startWatching()
    }

    public func startWatching() {
        watch?.cancel()
        watch = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                guard let pace = self?.pace else { return }
                try? await Task.sleep(for: pace.every, tolerance: pace.tolerance)
            }
        }
    }

    public func refresh() async {
        let runningFirst = mayReorder
        if isOpen { mayReorder = false }
        await enqueue { [world, memory] in await memory.update(with: await world.scan(), runningFirst: runningFirst) }
        hasLooked = true
    }

    public func click(_ id: TownHouse.ID) {
        isUsingKeys = false
        focusedAction = nil
        select(selected == id && steps[id] == nil ? nil : id)
    }

    public func click(_ action: BarAction) {
        isUsingKeys = false
        focusedAction = nil
        perform(action)
    }

    public func press(_ key: TownKey, perRow: Int) {
        if key == .escape {
            if bar?.isQuestion == true { return perform(.cancel) }
            return close()
        }
        isUsingKeys = true
        switch key {
        case .left: move(-1)
        case .right: move(1)
        case .up: move(-perRow)
        case .down: move(perRow)
        case .tab: moveFocus(1)
        case .backTab: moveFocus(-1)
        case .enter, .space:
            if let focusedAction, let actions = bar?.actions, actions.indices.contains(focusedAction) {
                perform(actions[focusedAction])
            } else if key == .enter, bar?.actions.contains(.open) == true {
                perform(.open)
            }
        case .escape: break
        }
    }

    private var pace: (every: Duration, tolerance: Duration) {
        if steps.values.contains(where: \.isBusy) { return (.milliseconds(200), .milliseconds(20)) }
        return isOpen ? (.seconds(1), .milliseconds(200)) : (.seconds(60), .seconds(30))
    }

    private func select(_ id: TownHouse.ID?) {
        guard id != selected else { return }
        leaveSelected()
        selected = id
        focusedAction = nil
    }

    private func leaveSelected() {
        if let selected, steps[selected]?.staysAfterLeaving == false { steps[selected] = nil }
    }

    private func move(_ distance: Int) {
        guard !houses.isEmpty else { return }
        focusedAction = nil
        guard let index = houses.firstIndex(where: { $0.id == selected }) else { return select(houses[0].id) }
        let next = index + distance
        if houses.indices.contains(next) {
            select(houses[next].id)
        } else if distance > 1, index / distance < (houses.count - 1) / distance {
            select(houses[houses.count - 1].id)
        }
    }

    private func moveFocus(_ distance: Int) {
        guard let count = bar?.actions.count, count > 0 else {
            focusedAction = nil
            return
        }
        let next = ((focusedAction ?? -1) + 1 + distance + count + 1) % (count + 1)
        focusedAction = next == 0 ? nil : next - 1
    }

    private func perform(_ action: BarAction) {
        guard let house = selectedHouse else { return }
        switch action {
        case .open:
            if let server = house.server { show(world.open(server) ? nil : .notOpened, on: house.id) }
        case .switchOff:
            guard let server = house.server else { return }
            if house.kind == .database { return show(.asking(server), on: house.id) }
            run(on: house.id) { [world] in await world.stop(server, .notAsked) }
        case .confirm:
            guard case .asking(let server) = steps[house.id] else { return }
            run(on: house.id) { [world] in await world.stop(server, .confirmed) }
        case .force:
            guard case .stillRunning(let permit) = steps[house.id] else { return }
            run(on: house.id) { [world] in await world.force(permit) }
        case .cancel: show(nil, on: house.id)
        case .forget: forget(house.id)
        }
    }

    private func run(on id: TownHouse.ID, _ stop: @escaping @Sendable () async -> StopResult) {
        guard steps[id]?.isBusy != true else { return }
        show(.switchingOff, on: id)
        startWatching()
        jobs[id] = Task {
            let result = await stop()
            await refresh()
            finish(result, on: id)
            jobs[id] = nil
        }
    }

    private func finish(_ result: StopResult, on id: TownHouse.ID) {
        guard let house = houses.first(where: { $0.id == id }) else {
            steps[id] = nil
            return
        }
        switch result {
        case .stopped, .alreadyGone: show(house.isRunning ? .startedAgain : .switchedOff, on: id)
        case .stillRunning(let permit): show(house.isRunning ? .stillRunning(permit) : .switchedOff, on: id)
        case .needsConfirmation: show(house.server.map { .asking($0) }, on: id)
        case .notAllowed: show(.notAllowed, on: id)
        case .startedAgain: show(.startedAgain, on: id)
        case .keptByChild: show(.keptOn, on: id)
        }
    }

    private func show(_ step: HouseStep?, on id: TownHouse.ID) {
        steps[id] = step
        guard id == selected, let bar else { return }
        focusedAction = isUsingKeys && bar.isQuestion ? 0 : nil
        if step != nil, let text = bar.spoken { announce(text) }
    }

    private func forget(_ id: TownHouse.ID) {
        let index = houses.firstIndex { $0.id == id } ?? 0
        jobs[id] = Task {
            await enqueue { [memory] in await memory.forget(id) }
            if isUsingKeys, selected == nil, !houses.isEmpty { select(houses[min(index, houses.count - 1)].id) }
            jobs[id] = nil
        }
    }

    private func enqueue(_ work: @escaping @Sendable () async -> [TownHouse]) async {
        let previous = queue
        let task = Task {
            await previous?.value
            apply(await work())
        }
        queue = task
        await task.value
    }

    private func apply(_ next: [TownHouse]) {
        for (id, step) in steps where !isStillTrue(step, of: next.first { $0.id == id }) {
            let isDark = next.contains { $0.id == id && !$0.isRunning }
            if case .stillRunning = step, isDark { steps[id] = .switchedOff } else { steps[id] = nil }
        }
        countDays(of: next)
        guard !next.elementsEqual(houses, by: looksTheSame) else { return }
        houses = next
        if selectedHouse == nil { selected = nil }
        if let focusedAction, bar?.actions.indices.contains(focusedAction) != true { self.focusedAction = nil }
        housesChanged()
    }

    private func countDays(of houses: [TownHouse]) {
        let date = now()
        let next = houses.reduce(into: [:]) { $0[$1.id] = $1.daysRunning(at: date) }
        if next != days { days = next }
    }

    private func isStillTrue(_ step: HouseStep, of house: TownHouse?) -> Bool {
        guard let house else { return false }
        return switch step {
        case .asking(let server): house.server?.id == server.id
        case .stillRunning(let permit): house.server?.id == permit.server.id
        case .switchedOff: !house.isRunning
        case .switchingOff, .problem: true
        }
    }

    private func looksTheSame(_ first: TownHouse, _ second: TownHouse) -> Bool {
        first.id == second.id && first.server == second.server && first.name == second.name
            && first.place == second.place && first.port == second.port && first.kind == second.kind
    }
}
