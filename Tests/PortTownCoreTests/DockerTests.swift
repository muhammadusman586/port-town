import Foundation
import Testing

@testable import PortTownCore

private let list = """
    [{"Id":"aaa","Names":["/shop-db-1"],"Image":"postgres:16","State":"running",
      "Ports":[{"IP":"0.0.0.0","PrivatePort":5432,"PublicPort":5434,"Type":"tcp"},
               {"IP":"::","PrivatePort":5432,"PublicPort":5434,"Type":"tcp"}],
      "Labels":{"com.docker.compose.project":"shop","com.docker.compose.service":"db",
                "com.docker.compose.project.working_dir":"/code/shop"}},
     {"Id":"bbb","Names":["/admin"],"Image":"mongo-express","State":"running",
      "Ports":[{"IP":"127.0.0.1","PrivatePort":8081,"PublicPort":8081,"Type":"tcp"}],"Labels":null},
     {"Id":"ccc","Names":["/hidden"],"Image":"redis","State":"running",
      "Ports":[{"PrivatePort":6379,"Type":"tcp"}],"Labels":{}},
     {"Id":"ddd","Names":["/names"],"Image":"dns","State":"running",
      "Ports":[{"IP":"0.0.0.0","PrivatePort":53,"PublicPort":53,"Type":"udp"}],"Labels":{}}]
    """

private final class FakeDocker: @unchecked Sendable {
    private let lock = NSLock()
    private var log: [String] = []
    private var next: DockerSocket.Answer?

    var changes: [String] { lock.withLock { log.filter { $0.hasPrefix("POST") } } }
    func answer(_ answer: DockerSocket.Answer?) { lock.withLock { next = answer } }

    var town: DockerTown {
        DockerTown { method, path, _ in
            self.lock.withLock {
                self.log.append("\(method) \(path)")
                if let next = self.next { return next }
                let details = #"{"State":{"StartedAt":"2026-12-28T06:18:38.653688921Z"}}"#
                return .reply(200, Data((path == "/containers/json" ? list : details).utf8))
            }
        }
    }
}

@Suite struct DockerTests {
    private let docker = FakeDocker()

    @Test func onlyContainersYouCanReachGetAHouse() async throws {
        let found = await docker.town.scan()
        #expect(found.map(\.name) == ["shop", "admin"])
        #expect(found.map(\.place) == ["db", nil])
        #expect(found.map(\.kind) == [.database, .project])
        #expect(found.map(\.port) == [5434, 8081])
        #expect(found.map(\.container) == ["shop-db-1", "admin"])
        #expect(found[0].listeners == [Listener(host: "*", port: 5434)])
        #expect(found[0].startedAt == (try Date("2026-12-28T06:18:38Z", strategy: .iso8601)))
    }

    @Test func aSlowDockerKeepsItsHousesAndAClosedOneDoesNot() async {
        let town = docker.town
        #expect(await town.scan().count == 2)
        docker.answer(.noReplyInTime)
        #expect(await town.scan().count == 2)
        docker.answer(.notThere)
        #expect(await town.scan().isEmpty)
    }

    @Test func databasesAskFirstAndNothingIsForcedUnasked() async throws {
        let town = docker.town
        let found = await town.scan()
        #expect(await town.stop(found[0]) == .needsConfirmation)
        #expect(docker.changes.isEmpty)
        docker.answer(.noReplyInTime)
        let permit = ForcePermit(server: found[0])
        #expect(await town.stop(found[0], database: .confirmed) == .stillRunning(permit))
        #expect(docker.changes == ["POST /containers/aaa/stop?t=-1"])
        docker.answer(.reply(204, Data()))
        #expect(await town.forceStop(permit) == .stopped)
        #expect(docker.changes.last == "POST /containers/aaa/kill")
    }

    @Test(arguments: [(204, StopResult.stopped), (304, .alreadyGone), (404, .alreadyGone), (500, .notAllowed)])
    func dockersAnswerIsReported(_ code: Int, _ result: StopResult) async {
        let town = docker.town
        let admin = await town.scan()[1]
        docker.answer(.reply(code, Data()))
        #expect(await town.stop(admin) == result)
    }

    @Test func containersAndProcessesAreNeverMixedUp() async throws {
        let town = docker.town
        let container = await town.scan()[1]
        let local = try #require(servers(process(10, "/Users/sam/bin/node", in: "/Users/sam/code/shop")).first)
        #expect(await town.stop(local, database: .confirmed) == .notAllowed)
        #expect(await ServerStopper().stop(container, database: .confirmed) == .notAllowed)
        #expect(await ServerStopper().forceStop(ForcePermit(server: container)) == .notAllowed)
        #expect(docker.changes.isEmpty)
    }

    @Test func answersAreReadWhole() {
        #expect(
            DockerSocket.reply(Data("HTTP/1.0 200 OK\r\nA: b\r\n\r\n[]\r\n\r\n".utf8))
                == .reply(200, Data("[]\r\n\r\n".utf8)))
        #expect(DockerSocket.reply(Data("nonsense".utf8)) == .notThere)
    }

    @Test func noDockerIsNoTrouble() async {
        let socket = DockerSocket(paths: ["/nowhere/docker.sock", String(repeating: "x", count: 300)])
        #expect(await socket.ask("GET", "/containers/json", patience: 1) == .notThere)
    }

    @Test func aContainerKeepsItsHouseAndLeavesNoRandomPorts() async throws {
        let temporary = try TemporaryFolder()
        let file = URL(filePath: temporary.path + "/town.json")
        func box(_ id: String, _ name: String, _ port: UInt16) -> Server {
            Server(
                id: ProcessIdentity(pid: 0, startedAtMicroseconds: 1, container: id), name: name, place: nil,
                kind: .project, port: port, listeners: [], folder: "", container: name)
        }
        let memory = TownMemory(file: file)
        let first = await memory.update(with: [box("a", "admin", 8081), box("b", "test", 32801)])
        #expect(await memory.update(with: []).map(\.name) == ["admin"])
        let again = await TownMemory(file: file).update(with: [box("c", "admin", 8082)])
        #expect(first.count == 2)
        #expect(again.map(\.port) == [8082])
        #expect(again.map(\.container) == ["admin"])
    }
}

/// Uses real containers it makes itself: PORT_TOWN_DOCKER=1 swift test --filter LiveDockerTests
@Suite(.enabled(if: ProcessInfo.processInfo.environment["PORT_TOWN_DOCKER"] != nil))
struct LiveDockerTests {
    private func docker(_ arguments: String...) throws -> String {
        let task = Process()
        let output = Pipe()
        task.executableURL = URL(filePath: "/usr/bin/env")
        task.arguments = ["docker"] + arguments
        task.standardOutput = output
        try task.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func withContainer(_ command: String, _ test: (Server, String) async throws -> Void) async throws {
        let id = try docker(
            "run", "-d", "--restart", "always", "--name", "port-town-test-" + UUID().uuidString.prefix(8).lowercased(),
            "-p", "127.0.0.1::8000", "redis:7", "sh", "-c", command)
        try #require(id.count == 64)
        defer { _ = try? docker("rm", "-f", id) }
        let server = try #require(await DockerTown().scan().first { $0.id.container == id })
        #expect(abs(server.startedAt.timeIntervalSinceNow) < 30)
        try await test(server, id)
    }

    private func state(_ id: String) throws -> String { try docker("inspect", "-f", "{{.State.Status}}", id) }

    @Test func stopsAndStaysStopped() async throws {
        try await withContainer("trap 'exit 0' TERM; while :; do sleep 0.2; done") { server, id in
            #expect(await DockerTown().stop(server) == .stopped)
            try await Task.sleep(for: .seconds(2))
            #expect(try state(id) == "exited")
            #expect(await DockerTown().stop(server) == .alreadyGone)
        }
    }

    @Test func aStubbornContainerIsLeftRunningUntilForced() async throws {
        try await withContainer("trap '' TERM; while :; do sleep 0.2; done") { server, id in
            #expect(await DockerTown(patience: 1).stop(server) == .stillRunning(ForcePermit(server: server)))
            try await Task.sleep(for: .seconds(14))
            #expect(try state(id) == "running")
            #expect(await DockerTown().forceStop(ForcePermit(server: server)) == .stopped)
            try await Task.sleep(for: .seconds(2))
            #expect(try state(id) == "exited")
        }
    }
}
