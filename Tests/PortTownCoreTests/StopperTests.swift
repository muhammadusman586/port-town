import Darwin
import Foundation
import Testing

@testable import PortTownCore

private final class Stage: ProcessReading, @unchecked Sendable {
    private let lock = NSLock()
    private var running: [RunningProcess]
    private var signals: [String] = []
    private let react: (Int32, Int32) -> (Int32, [RunningProcess]?)

    init(
        _ running: [RunningProcess], react: @escaping (Int32, Int32) -> (Int32, [RunningProcess]?) = { _, _ in (0, []) }
    ) {
        self.running = running
        self.react = react
    }

    var sent: [String] { lock.withLock { signals } }

    func change(_ next: [RunningProcess]) { lock.withLock { running = next } }
    func processes() -> [RunningProcess] { lock.withLock { running } }
    func process(_ pid: Int32) -> RunningProcess? { processes().first { $0.identity.pid == pid } }

    func stopper() -> ServerStopper {
        ServerStopper(
            reader: self, home: "/Users/sam", user: 501, patience: .milliseconds(120), restartWatch: .milliseconds(120)
        ) { pid, signal in
            self.lock.withLock {
                self.signals.append("\(pid) \(signal)")
                let (result, next) = self.react(pid, signal)
                if let next { self.running = next }
                return result
            }
        }
    }
}

private let node = "/Users/sam/bin/node"
private let shop = process(10, node, in: "/Users/sam/code/shop")
private let postgres = process(20, "/opt/homebrew/bin/postgres", ports: [5432])

private func server(_ process: RunningProcess) throws -> Server { try #require(servers(process).first) }

private func copy(_ original: RunningProcess, pid: Int32? = nil, started: UInt64? = nil, executable: String? = nil)
    -> RunningProcess
{
    RunningProcess(
        identity: ProcessIdentity(
            pid: pid ?? original.identity.pid,
            startedAtMicroseconds: started ?? original.identity.startedAtMicroseconds),
        parent: original.parent, user: original.user, name: original.name,
        executable: executable ?? original.executable, folder: original.folder, listeners: original.listeners)
}

@Suite struct StopperTests {
    @Test func asksPolitelyAndReportsStopped() async throws {
        let stage = Stage([shop])
        #expect(await stage.stopper().stop(try server(shop)) == .stopped)
        #expect(stage.sent == ["10 15"])
    }

    @Test func aReusedPidIsNeverSignalled() async throws {
        let stage = Stage([copy(shop, started: 99)])
        #expect(await stage.stopper().stop(try server(shop)) == .alreadyGone)
        #expect(stage.sent.isEmpty)
    }

    @Test func aReusedPidIsNeverForced() async throws {
        let stage = Stage([shop]) { _, _ in (0, nil) }
        guard case .stillRunning(let permit) = await stage.stopper().stop(try server(shop)) else {
            Issue.record("Expected a server that is still running")
            return
        }
        stage.change([copy(shop, started: 99)])
        #expect(await stage.stopper().forceStop(permit) == .alreadyGone)
        #expect(stage.sent == ["10 15"])
    }

    @Test func forceNeedsASecondCall() async throws {
        let stage = Stage([shop]) { _, signal in (0, signal == SIGKILL ? [] : nil) }
        guard case .stillRunning(let permit) = await stage.stopper().stop(try server(shop)) else {
            Issue.record("Expected a server that is still running")
            return
        }
        #expect(stage.sent == ["10 15"])
        #expect(await stage.stopper().forceStop(permit) == .stopped)
        #expect(stage.sent == ["10 15", "10 9"])
    }

    @Test func databasesNeedConfirmation() async throws {
        let stage = Stage([postgres])
        #expect(await stage.stopper().stop(try server(postgres)) == .needsConfirmation)
        #expect(stage.sent.isEmpty)
        #expect(await stage.stopper().stop(try server(postgres), database: .confirmed) == .stopped)
        #expect(stage.sent == ["20 15"])
    }

    @Test(arguments: [-10, -1, 0, 1, getpid()])
    func unsafePidsAreRefused(_ pid: Int32) async throws {
        let unsafe = copy(shop, pid: pid)
        let stage = Stage([unsafe])
        #expect(await stage.stopper().stop(try server(unsafe)) == .notAllowed)
        #expect(await stage.stopper().forceStop(ForcePermit(server: try server(unsafe))) == .notAllowed)
        #expect(stage.sent.isEmpty)
    }

    @Test(arguments: [
        "/usr/libexec/rapportd", "/Applications/Docker.app/Contents/MacOS/com.docker.backend",
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "/opt/homebrew/bin/redis-server",
    ])
    func aProcessThatBecameSomethingElseIsRefused(_ executable: String) async throws {
        let stage = Stage([copy(shop, executable: executable)])
        #expect(await stage.stopper().stop(try server(shop), database: .confirmed) == .notAllowed)
        #expect(await stage.stopper().forceStop(ForcePermit(server: try server(shop))) == .notAllowed)
        #expect(stage.sent.isEmpty)
    }

    @Test func otherUsersAreRefused() async throws {
        let stage = Stage([process(10, node, in: "/Users/sam/code/shop", user: 0)])
        #expect(await stage.stopper().stop(try server(shop)) == .notAllowed)
        #expect(stage.sent.isEmpty)
    }

    @Test func aChildTheScannerLeavesOutIsRefused() async throws {
        let child = process(11, node, in: "/Users/sam/code/shop", parent: 10)
        let stage = Stage([shop, child])
        #expect(await stage.stopper().stop(try server(child)) == .notAllowed)
        #expect(stage.sent.isEmpty)
    }

    @Test func refusedSignalIsNotCalledStopped() async throws {
        let refused = Stage([shop]) { _, _ in (EPERM, nil) }
        #expect(await refused.stopper().stop(try server(shop)) == .notAllowed)
        let gone = Stage([shop]) { _, _ in (ESRCH, nil) }
        #expect(await gone.stopper().stop(try server(shop)) == .alreadyGone)
    }

    @Test func aRestartIsReported() async throws {
        let next = copy(shop, pid: 12, started: 99)
        let stage = Stage([shop]) { _, _ in (0, [next]) }
        #expect(await stage.stopper().stop(try server(shop)) == .startedAgain(try server(next)))
        #expect(stage.sent == ["10 15"])
    }

    @Test func anotherServerOnTheSamePortIsNotARestart() async throws {
        let neighbour = process(30, node, in: "/Users/sam/code/other", hosts: ["*"])
        let stage = Stage([shop, neighbour]) { _, _ in (0, [neighbour]) }
        #expect(await stage.stopper().stop(try server(shop)) == .stopped)
    }
}
