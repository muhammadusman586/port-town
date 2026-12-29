import Foundation
import Testing

@testable import PortTownCore

private let node = "/Users/sam/.nvm/versions/node/v24/bin/node"

@Suite struct RulesTests {
    @Test func twoAddressesBecomeOneServer() {
        let found = servers(process(1, node, in: "/Users/sam/code/shop", hosts: ["127.0.0.1", "::1"]))
        #expect(found.count == 1)
        #expect(found.first?.listeners.count == 2)
    }

    @Test func projectPortWinsOverHelperPorts() {
        let found = servers(process(1, node, in: "/Users/sam/code/shop", ports: [50123, 9229, 5173, 24678]))
        #expect(found.map(\.port) == [5173])
    }

    @Test func childSharingTheSocketIsNotASecondServer() {
        let found = servers(
            process(10, node, in: "/Users/sam/code/shop"),
            process(11, node, in: "/Users/sam/code/shop", parent: 10)
        )
        #expect(found.map(\.id.pid) == [10])
    }

    @Test func childWithItsOwnPortIsItsOwnServer() {
        let found = servers(
            process(10, node, in: "/Users/sam/code/shop"),
            process(11, node, in: "/Users/sam/code/shop", parent: 10, ports: [3000, 4000])
        )
        #expect(found.map(\.port) == [3000, 4000])
    }

    @Test func samePortOnUnrelatedProcessesStaysSeparate() {
        let found = servers(
            process(1, "/opt/homebrew/bin/postgres", ports: [5432]),
            process(2, node, in: "/Users/sam/code/shop", ports: [5432], hosts: ["*"])
        )
        #expect(found.count == 2)
    }

    @Test func databasesAreNamedAfterTheProgram() {
        let found = servers(
            process(1, "/opt/homebrew/Cellar/redis/8/bin/redis-server", in: "/opt/homebrew/var/db/redis"),
            process(2, "/Applications/Postgres.app/Contents/Versions/17/bin/postgres", ports: [5432])
        )
        #expect(found.map(\.name) == ["Redis", "Postgres"])
        #expect(found.allSatisfy { $0.kind == .database })
    }

    @Test(arguments: [
        "/usr/libexec/rapportd",
        "/System/Library/CoreServices/AirPlay Receiver.app/Contents/MacOS/AirPlay Receiver",
        "/Applications/Docker.app/Contents/MacOS/com.docker.backend",
        "/opt/homebrew/bin/limactl",
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        "/Applications/Some App.app/Contents/Resources/bin/redis-server",
        "/Users/sam/Library/Application Support/com.raycast.macos/node/bin/node",
        "",
    ])
    func leftOut(_ executable: String) {
        #expect(servers(process(1, executable)).isEmpty)
    }

    @Test func otherUsersAreLeftOut() {
        #expect(servers(process(1, node, in: "/Users/sam/code/shop", user: 502)).isEmpty)
    }

    @Test func applePythonInAProjectIsShown() {
        let python =
            "/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework"
            + "/Versions/3.9/Resources/Python.app/Contents/MacOS/Python"
        #expect(servers(process(1, python, in: "/Users/sam/code/notes")).map(\.name) == ["notes"])
    }

    @Test func aServerWithoutAProjectKeepsItsProgramName() {
        let found = servers(process(1, "/opt/homebrew/bin/ollama", in: "/Users/sam"))
        #expect(found.map(\.name) == ["ollama"])
        #expect(found.map(\.kind) == [.tool])
    }
}
