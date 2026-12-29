import Foundation
import Testing

@testable import PortTownCore

private final class NotebookBrowser: Browser, @unchecked Sendable {
    var opened: [String] = []

    func open(_ address: URL) -> Bool {
        opened.append(address.absoluteString)
        return true
    }
}

@Suite struct OpenerTests {
    private let browser = NotebookBrowser()

    @Test func projectsAndToolsOpenOnLocalhost() throws {
        let found = servers(
            process(1, "/Users/sam/bin/node", in: "/Users/sam/code/shop", ports: [5173], hosts: ["::1"]),
            process(2, "/opt/homebrew/bin/ollama", in: "/Users/sam", ports: [11434])
        )
        #expect(found.allSatisfy { ServerOpener(browser: browser).open($0) })
        #expect(browser.opened == ["http://localhost:5173", "http://localhost:11434"])
    }

    @Test func databasesDoNotOpen() throws {
        let database = try #require(servers(process(1, "/opt/homebrew/bin/postgres", ports: [5432])).first)
        #expect(database.address == nil)
        #expect(!ServerOpener(browser: browser).open(database))
        #expect(browser.opened.isEmpty)
    }
}
