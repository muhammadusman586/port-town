import Foundation
import PortTownCore
import PortTownUI

final class Neighbourhood {
    let root: String
    private var running: [(task: Process, input: Pipe)] = []

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "try-port-town-\(getpid())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        root = folder.path.withCString { realpath($0, nil) }.map { String(cString: $0) } ?? folder.path
    }

    var file: URL { URL(filePath: root + "/town.json") }

    var world: TownWorld {
        let scanner = ServerScanner()
        let stopper = ServerStopper(patience: .seconds(1))
        let ours = root + "/"
        return TownWorld(
            scan: { await scanner.scan().filter { $0.folder.hasPrefix(ours) } },
            open: { server in
                print("Would open", server.address?.absoluteString ?? "nothing")
                return true
            },
            stop: { $0.folder.hasPrefix(ours) ? await stopper.stop($0, database: $1) : .notAllowed },
            force: { $0.server.folder.hasPrefix(ours) ? await stopper.forceStop($0) : .notAllowed }
        )
    }

    func start(_ name: String, _ port: UInt16, mode: String = "one", program: String = "TestServer") throws {
        let folder = root + "/" + name
        let built = Bundle.main.executableURL!.deletingLastPathComponent().appending(path: "TestServer")
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try "{}".write(toFile: folder + "/package.json", atomically: true, encoding: .utf8)
        let copy = URL(filePath: root + "/bin/" + program)
        if !FileManager.default.fileExists(atPath: copy.path) {
            try FileManager.default.createDirectory(atPath: root + "/bin", withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: built, to: copy)
        }
        let task = Process()
        let input = Pipe()
        task.executableURL = copy
        task.arguments = [mode, String(port)]
        task.currentDirectoryURL = URL(filePath: folder)
        task.standardInput = input
        task.standardOutput = FileHandle.nullDevice
        try task.run()
        running.append((task, input))
    }

    func leave() {
        for (task, input) in running {
            try? input.fileHandleForWriting.close()
            task.waitUntilExit()
        }
        try? FileManager.default.removeItem(atPath: root)
    }
}
