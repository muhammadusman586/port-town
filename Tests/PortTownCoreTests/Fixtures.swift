import Foundation
import Testing

@testable import PortTownCore

struct SampleReader: ProcessReading {
    let sample: [RunningProcess]
    func processes() -> [RunningProcess] { sample }
    func process(_ pid: Int32) -> RunningProcess? { sample.first { $0.identity.pid == pid } }
}

func process(
    _ pid: Int32,
    _ executable: String,
    in folder: String = "/",
    parent: Int32 = 1,
    user: UInt32 = 501,
    ports: [UInt16] = [3000],
    hosts: [String] = ["127.0.0.1"]
) -> RunningProcess {
    RunningProcess(
        identity: ProcessIdentity(pid: pid, startedAtMicroseconds: 1_000_000 + UInt64(pid)),
        parent: parent,
        user: user,
        name: (executable as NSString).lastPathComponent,
        executable: executable,
        folder: folder,
        listeners: ports.flatMap { port in hosts.map { Listener(host: $0, port: port) } }
    )
}

func servers(_ sample: RunningProcess..., home: String = "/Users/sam") -> [Server] {
    ServerScanner(reader: SampleReader(sample: sample), home: home, user: 501).servers(from: sample)
}

final class TemporaryFolder {
    let path: String

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "port-town-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        path = try #require(folder.path.withCString { realpath($0, nil) }.map { String(cString: $0) })
    }

    deinit { try? FileManager.default.removeItem(atPath: path) }

    @discardableResult
    func folder(_ name: String) throws -> String {
        try FileManager.default.createDirectory(atPath: path + "/" + name, withIntermediateDirectories: true)
        return path + "/" + name
    }

    func file(_ name: String, _ text: String = "") throws {
        try text.write(toFile: path + "/" + name, atomically: true, encoding: .utf8)
    }
}
