import PortTownCore

enum HouseStep: Equatable {
    case asking(Server)
    case switchingOff
    case stillRunning(ForcePermit)
    case switchedOff
    case problem(String)

    static let notAllowed = HouseStep.problem("Not allowed to switch this off.")
    static let startedAgain = HouseStep.problem("Something started it again.")
    static let keptOn = HouseStep.problem("Another process kept it running.")
    static let notOpened = HouseStep.problem("The browser did not open.")

    var isBusy: Bool { self == .switchingOff }

    var staysAfterLeaving: Bool {
        switch self {
        case .switchingOff, .stillRunning, .switchedOff: true
        case .asking, .problem: false
        }
    }
}

public enum BarAction: String, Identifiable, Sendable {
    case open = "Open"
    case switchOff = "Switch off"
    case cancel = "Cancel"
    case confirm = "Switch it off"
    case force = "Force stop"
    case forget = "Forget"

    public var id: String { rawValue }
}

public struct HouseBar: Equatable, Sendable {
    public var message: String?
    public var status: String?
    public var age: String?
    public var actions: [BarAction]

    public init(message: String? = nil, status: String? = nil, age: String? = nil, actions: [BarAction] = []) {
        self.message = message
        self.status = status
        self.age = age
        self.actions = actions
    }

    init(_ house: TownHouse, step: HouseStep?, days: Int? = nil) {
        guard house.isRunning else {
            let isOurs = step == .switchedOff || step == .switchingOff
            self.init(status: isOurs ? "Switched off" : "Stopped", actions: step == .switchingOff ? [] : [.forget])
            return
        }
        let usual: [BarAction] = house.kind == .database ? [.switchOff] : [.open, .switchOff]
        switch step {
        case .asking: self.init(message: "Switch it off? Projects may be using it.", actions: [.cancel, .confirm])
        case .switchingOff: self.init(status: "Switching off…")
        case .stillRunning: self.init(message: "Still running. Force stop may lose work.", actions: [.cancel, .force])
        case .problem(let text): self.init(message: text, actions: usual)
        case .switchedOff, nil:
            let facts = [house.container.map { _ in "In Docker" }, days.map(Self.age)].compactMap(\.self)
            self.init(age: facts.isEmpty ? nil : facts.joined(separator: " · "), actions: usual)
        }
    }

    private static func age(_ days: Int) -> String { "Running for \(days) \(days == 1 ? "day" : "days")" }

    var spoken: String? { message ?? status }
    public var isQuestion: Bool { actions.first == .cancel }
}
