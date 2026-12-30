import Foundation
import Observation
import PortTownCore

public struct SpaceWorld: Sendable {
    let find: [@Sendable () async -> [Leftover]]
    let clear: @Sendable (Leftover) async -> ClearResult

    public init(
        find: [@Sendable () async -> [Leftover]], clear: @escaping @Sendable (Leftover) async -> ClearResult
    ) {
        self.find = find
        self.clear = clear
    }

    public static var thisMac: SpaceWorld {
        let finder = LeftoverFinder()
        return SpaceWorld(
            find: [
                { await finder.projects() }, { await finder.caches() }, { await finder.temporaryFolders() },
            ],
            clear: { await finder.clear($0) })
    }
}

enum SpaceAction: String, Identifiable, Sendable {
    case lookAgain = "Look again"
    case showInFinder = "Show in Finder"
    case delete = "Delete"
    case cancel = "Cancel"
    case confirm = "Delete for good"

    var id: String { rawValue }
}

struct SpaceBar: Equatable {
    var title: String
    var detail: String?
    var actions: [SpaceAction] = []

    var isQuestion: Bool { actions.first == .cancel }
}

enum SpaceRow: Hashable {
    case all(LeftoverKind)
    case item(Leftover.ID)
}

@MainActor
@Observable
public final class SpaceModel {
    private(set) var items: [Leftover] = []
    private(set) var chosen: Set<Leftover.ID> = []
    private(set) var isLooking = false
    private(set) var isClearing = false
    private(set) var isAsking = false
    private(set) var message: String?
    private(set) var focused: SpaceRow?
    private(set) var focusedAction: Int?
    private(set) var isUsingKeys = false

    @ObservationIgnored var close: () -> Void = {}
    @ObservationIgnored var announce: (String) -> Void = { _ in }
    @ObservationIgnored var reveal: (Leftover) -> Void = { _ in }
    @ObservationIgnored private(set) var job: Task<Void, Never>?
    @ObservationIgnored private var lookedAt = Date.distantPast

    @ObservationIgnored private var search: Task<Void, Never>?
    private let world: SpaceWorld

    init(world: SpaceWorld) { self.world = world }

    var chosenItems: [Leftover] { items.filter { chosen.contains($0.id) } }
    var chosenSize: Int64 { chosenItems.map(\.size).reduce(0, +) }

    func items(_ kind: LeftoverKind) -> [Leftover] { items.filter { $0.kind == kind } }

    var rows: [SpaceRow] {
        LeftoverKind.allCases.flatMap { kind -> [SpaceRow] in
            let items = items(kind)
            guard !items.isEmpty else { return [] }
            return (kind.canBeCleared ? [.all(kind)] : []) + items.map { .item($0.id) }
        }
    }

    var focusedItem: Leftover? { items.first { focused == .item($0.id) } }

    var bar: SpaceBar {
        let size = Self.text(chosenSize)
        if isClearing { return SpaceBar(title: "Deleting…", detail: size) }
        if isAsking {
            let count = chosen.count
            return SpaceBar(
                title: "Delete \(count) \(count == 1 ? "item" : "items")?",
                detail: "About \(size). It skips the Trash.",
                actions: [.cancel, .confirm])
        }
        let show: [SpaceAction] = focusedItem == nil ? [] : [.showInFinder]
        if isLooking {
            return SpaceBar(title: "Looking for leftovers…", detail: "This can take a few minutes.", actions: show)
        }
        if !chosen.isEmpty { return SpaceBar(title: "\(chosen.count) chosen", detail: size, actions: show + [.delete]) }
        if let item = focusedItem {
            let detail = item.kind.canBeCleared ? item.place : "May hold unsaved work. Delete it by hand."
            return SpaceBar(title: item.name, detail: detail, actions: show)
        }
        return SpaceBar(
            title: message ?? (items.isEmpty ? "Nothing to delete" : "Choose what to delete"), actions: [.lookAgain])
    }

    func opened() {
        guard !isLooking, !isClearing, Date().timeIntervalSince(lookedAt) > 5 * 60 else { return }
        job = Task { await look() }
    }

    func closed() {
        isAsking = false
        focused = nil
        focusedAction = nil
        isUsingKeys = false
    }

    func click(_ row: SpaceRow) {
        guard !isClearing else { return }
        isUsingKeys = false
        focused = row
        focusedAction = nil
        toggle(row)
    }

    func click(_ action: SpaceAction) {
        isUsingKeys = false
        focusedAction = nil
        perform(action)
    }

    func press(_ key: TownKey) {
        if key == .escape { return isAsking ? perform(.cancel) : close() }
        isUsingKeys = true
        switch key {
        case .up, .left: move(-1)
        case .down, .right: move(1)
        case .tab: moveFocus(1)
        case .backTab: moveFocus(-1)
        case .enter, .space:
            if let focusedAction, bar.actions.indices.contains(focusedAction) {
                perform(bar.actions[focusedAction])
            } else if let focused {
                toggle(focused)
            }
        case .escape: break
        }
    }

    private func move(_ distance: Int) {
        guard !isAsking, !isClearing, !rows.isEmpty else { return }
        focusedAction = nil
        let next = focused.flatMap(rows.firstIndex).map { $0 + distance } ?? 0
        focused = rows[min(max(next, 0), rows.count - 1)]
    }

    private func moveFocus(_ distance: Int) {
        let count = bar.actions.count
        guard count > 0 else {
            focusedAction = nil
            return
        }
        let next = ((focusedAction ?? -1) + 1 + distance + count + 1) % (count + 1)
        focusedAction = next == 0 ? nil : next - 1
    }

    private func toggle(_ row: SpaceRow) {
        isAsking = false
        message = nil
        switch row {
        case .all(let kind): choose(items(kind), !items(kind).allSatisfy(isChosen))
        case .item(let id): choose(items.filter { $0.id == id }, !chosen.contains(id))
        }
    }

    private func perform(_ action: SpaceAction) {
        switch action {
        case .lookAgain: job = Task { await look() }
        case .showInFinder: focusedItem.map(reveal)
        case .delete:
            isAsking = true
            focusedAction = isUsingKeys ? 0 : nil
            announce([bar.title, bar.detail ?? ""].joined(separator: " "))
        case .cancel:
            isAsking = false
            focusedAction = nil
        case .confirm:
            guard isAsking else { return }
            isAsking = false
            focusedAction = nil
            job = Task { await clearChosen() }
        }
    }

    func isChosen(_ item: Leftover) -> Bool { chosen.contains(item.id) }

    func choose(_ some: [Leftover], _ isOn: Bool) {
        guard !isClearing else { return }
        let ids = some.filter(\.kind.canBeCleared).map(\.id)
        if isOn { chosen.formUnion(ids) } else { chosen.subtract(ids) }
    }

    /// Nothing is chosen at first: what goes is always the person's own pick.
    func look() async {
        guard !isClearing else { return }
        search?.cancel()
        items = []
        chosen = []
        focused = nil
        focusedAction = nil
        message = nil
        isLooking = true
        let next = Task { [world] in
            await withTaskGroup(of: [Leftover].self) { group in
                for find in world.find { group.addTask { await find() } }
                for await found in group where !Task.isCancelled { items += found }
            }
            guard !Task.isCancelled else { return }
            isLooking = false
            lookedAt = Date()
        }
        search = next
        await next.value
    }

    func clearChosen() async {
        let going = chosenItems
        guard !going.isEmpty, !isClearing, !isLooking else { return }
        isClearing = true
        message = nil
        var freed: Int64 = 0
        var inUse = 0
        var failed = 0
        for item in going {
            switch await world.clear(item) {
            case .cleared:
                freed += item.size
                items.removeAll { $0.id == item.id }
            case .nowInUse: inUse += 1
            case .failed: failed += 1
            }
            chosen.remove(item.id)
        }
        isClearing = false
        message = [
            "Freed \(Self.text(freed)).", inUse > 0 ? "\(inUse) in use again." : nil,
            failed > 0 ? "\(failed) not deleted." : nil,
        ].compactMap(\.self).joined(separator: " ")
        focused = nil
        message.map(announce)
    }

    static func text(_ size: Int64) -> String { size.formatted(.byteCount(style: .file)) }
}
