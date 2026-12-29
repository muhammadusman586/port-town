import Foundation
import Testing

@testable import PortTownCore

final class LiveServer {
    let port: UInt16
    let child: Int32
    let pid: Int32
    private let task = Process()
    private let input = Pipe()

    static var program: URL {
        Bundle(for: LiveServer.self).bundleURL.deletingLastPathComponent().appending(path: "TestServer")
    }

    init(_ mode: String, port wanted: UInt16 = 0, in folder: String, program: URL = LiveServer.program) throws {
        let output = Pipe()
        task.executableURL = program
        task.arguments = [mode, String(wanted)]
        task.currentDirectoryURL = URL(filePath: folder)
        task.standardInput = input
        task.standardOutput = output
        try task.run()
        let line = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self)
        let parts = line.split(whereSeparator: \.isWhitespace)
        port = try #require(parts.first.flatMap { UInt16($0) })
        child = try #require(parts.last.flatMap { Int32($0) })
        pid = task.processIdentifier
    }

    func close() {
        try? input.fileHandleForWriting.close()
        task.waitUntilExit()
    }

    deinit { close() }
}

@Suite(.serialized) struct LiveScanTests {
    private let temporary: TemporaryFolder
    private let folder: String

    init() throws {
        temporary = try TemporaryFolder()
        folder = try temporary.folder("tiny-shop")
        try temporary.file("tiny-shop/package.json", "{}")
    }

    @Test func findsAServerAndForgetsItAfterItCloses() async throws {
        let before = Date()
        let live = try LiveServer("one", in: folder)
        let found = try #require(await ServerScanner().scan().first { $0.id.pid == live.pid })
        #expect(found.port == live.port)
        #expect(found.name == "tiny-shop")
        #expect(found.kind == .project)
        #expect(abs(found.startedAt.timeIntervalSince(before)) < 5)
        live.close()
        #expect(await ServerScanner().scan().allSatisfy { $0.id.pid != live.pid })
    }

    @Test func twoRealAddressesBecomeOneServer() async throws {
        let live = try LiveServer("two-addresses", in: folder)
        let found = await ServerScanner().scan().filter { $0.id.pid == live.pid }
        #expect(found.count == 1)
        #expect(Set(found.flatMap(\.listeners).map(\.host)) == ["127.0.0.1", "::1"])
    }

    @Test func twoRealPortsStayOneServer() async throws {
        let live = try LiveServer("two-ports", in: folder)
        let found = await ServerScanner().scan().filter { $0.id.pid == live.pid }
        #expect(found.count == 1)
        #expect(found.first?.listeners.count == 2)
    }

    @Test func aChildHoldingTheSameSocketIsLeftOut() async throws {
        let live = try LiveServer("shared", in: folder)
        let raw = ProcessReader().processes().filter { [live.pid, live.child].contains($0.identity.pid) }
        #expect(raw.filter { !$0.listeners.isEmpty }.count == 2)
        let found = await ServerScanner().scan().filter { [live.pid, live.child].contains($0.id.pid) }
        #expect(found.map(\.id.pid) == [live.pid])
    }

    @Test func aScanTakesLessThanOneSecond() async {
        let time = await ContinuousClock().measure { _ = await ServerScanner().scan() }
        #expect(time < .seconds(1))
    }

    @Test func matchesLsof() async throws {
        var differences: Set<String> = ["not compared"]
        for _ in 0..<5 where !differences.isEmpty {
            let before = try lsof()
            let mine = Set(
                ProcessReader().processes().flatMap { process in
                    process.listeners.map { "\(process.identity.pid) \($0.host) \($0.port)" }
                })
            let after = try lsof()
            differences = before.intersection(after).subtracting(mine).union(mine.subtracting(before.union(after)))
            #expect(!mine.isEmpty)
        }
        #expect(differences.isEmpty)
    }

    private func lsof() throws -> Set<String> {
        let task = Process()
        let output = Pipe()
        task.executableURL = URL(filePath: "/usr/sbin/lsof")
        task.arguments = ["-nP", "-a", "-u", String(getuid()), "-iTCP", "-sTCP:LISTEN", "-Fpn"]
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        try task.run()
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        task.waitUntilExit()
        var pid = ""
        var found: Set<String> = []
        for line in text.split(separator: "\n") {
            if line.hasPrefix("p") { pid = String(line.dropFirst()) }
            guard line.hasPrefix("n"), let colon = line.lastIndex(of: ":") else { continue }
            let host = line[line.index(after: line.startIndex)..<colon].trimmingCharacters(in: ["[", "]"])
            found.insert("\(pid) \(host) \(line[line.index(after: colon)...])")
        }
        return found
    }
}
