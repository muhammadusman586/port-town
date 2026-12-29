import Darwin
import Foundation
import Testing

@testable import PortTownCore

private final class OwnProcesses: @unchecked Sendable {
    private let lock = NSLock()
    private var pids: Set<Int32> = []

    func allow(_ pid: Int32) { _ = lock.withLock { pids.insert(pid) } }

    func stopper() -> ServerStopper {
        ServerStopper(reader: ProcessReader(), patience: .milliseconds(700), restartWatch: .milliseconds(900)) {
            pid, signal in
            guard self.lock.withLock({ self.pids.contains(pid) }) else {
                Issue.record("A test tried to signal a process it did not start")
                return EPERM
            }
            return kill(pid, signal) == 0 ? 0 : errno
        }
    }
}

@Suite struct LiveStopTests {
    private let temporary: TemporaryFolder
    private let folder: String
    private let own = OwnProcesses()

    init() throws {
        temporary = try TemporaryFolder()
        folder = try temporary.folder("tiny-shop")
        try temporary.file("tiny-shop/package.json", "{}")
    }

    private func find(_ matches: (Server) -> Bool) async throws -> Server {
        for _ in 0..<40 {
            if let found = await ServerScanner().scan().first(where: matches) { return found }
            try await Task.sleep(for: .milliseconds(50))
        }
        return try #require(nil as Server?)
    }

    @Test func stopsARealServer() async throws {
        let live = try LiveServer("one", in: folder)
        own.allow(live.pid)
        let server = try await find { $0.id.pid == live.pid }
        #expect(await own.stopper().stop(server) == .stopped)
        #expect(await own.stopper().stop(server) == .alreadyGone)
    }

    @Test func aStubbornServerNeedsForce() async throws {
        let live = try LiveServer("stubborn", in: folder)
        own.allow(live.pid)
        let server = try await find { $0.id.pid == live.pid }
        guard case .stillRunning(let permit) = await own.stopper().stop(server) else {
            Issue.record("Expected a server that is still running")
            return
        }
        #expect(ProcessReader().process(live.pid) != nil)
        #expect(await own.stopper().forceStop(permit) == .stopped)
        #expect(ProcessReader().process(live.pid) == nil)
    }

    @Test func aWatcherStartingItAgainIsReportedAndLeftAlone() async throws {
        let port = try LiveServer("one", in: folder).port
        let live = try LiveServer("watcher", port: port, in: folder)
        let server = try await find { $0.port == port }
        #expect(ProcessReader().process(server.id.pid)?.parent == live.pid)
        own.allow(server.id.pid)
        guard case .startedAgain(let next) = await own.stopper().stop(server) else {
            Issue.record("Expected a server that started again")
            return
        }
        #expect(next.id != server.id)
        #expect(next.port == port)
        #expect(ProcessReader().process(live.pid) != nil)
    }

    @Test func aChildKeepingThePortIsReported() async throws {
        let live = try LiveServer("shared", in: folder)
        own.allow(live.pid)
        let server = try await find { $0.id.pid == live.pid }
        guard case .keptByChild(let child) = await own.stopper().stop(server) else {
            Issue.record("Expected a child that kept the port")
            return
        }
        #expect(child.id.pid == live.child)
    }

    @Test func aRealDatabaseProgramAsksFirst() async throws {
        let program = URL(filePath: temporary.path + "/postgres")
        try FileManager.default.copyItem(at: LiveServer.program, to: program)
        let live = try LiveServer("one", in: folder, program: program)
        own.allow(live.pid)
        let server = try await find { $0.id.pid == live.pid }
        #expect(server.kind == .database)
        #expect(await own.stopper().stop(server) == .needsConfirmation)
        #expect(ProcessReader().process(live.pid) != nil)
        #expect(await own.stopper().stop(server, database: .confirmed) == .stopped)
    }
}
