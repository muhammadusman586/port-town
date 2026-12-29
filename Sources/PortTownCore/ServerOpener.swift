import AppKit

public protocol Browser: Sendable {
    func open(_ address: URL) -> Bool
}

public struct DefaultBrowser: Browser {
    public init() {}

    public func open(_ address: URL) -> Bool { NSWorkspace.shared.open(address) }
}

public struct ServerOpener: Sendable {
    private let browser: any Browser

    public init(browser: any Browser = DefaultBrowser()) {
        self.browser = browser
    }

    public func open(_ server: Server) -> Bool {
        guard let address = server.address else { return false }
        return browser.open(address)
    }
}

extension Server {
    public var address: URL? {
        kind == .database ? nil : URL(string: "http://localhost:\(port)")
    }
}
