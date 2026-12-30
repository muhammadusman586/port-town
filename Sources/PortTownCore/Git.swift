import Foundation

struct Git: Sendable {
    /// /usr/bin/git is left out: without developer tools it opens an install window.
    private static let places = [
        "/opt/homebrew/bin/git", "/usr/local/bin/git", "/Library/Developer/CommandLineTools/usr/bin/git",
        "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
    ]

    private static let unfinished = [
        "locked", "rebase-merge", "rebase-apply", "MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "BISECT_LOG",
    ]
    private static let rebuilt: Set<String> = ["node_modules", ".next", ".turbo", ".DS_Store", "next-env.d.ts"]

    private let program: String

    init?() {
        guard let program = Self.places.first(where: FileManager.default.isExecutableFile) else { return nil }
        self.program = program
    }

    func tracksPackages(in root: String) -> Bool {
        run(["ls-files", "-z", "--", ":(glob)**/node_modules/**"], in: root) != ""
    }

    /// True only when removing the worktree loses nothing. Any doubt, or any git error, means false.
    func isSafeToRemove(_ worktree: String, folder: String) -> Bool {
        guard !Self.unfinished.contains(where: { FileManager.default.fileExists(atPath: folder + "/" + $0) }),
            let status = run(
                ["status", "--porcelain", "-z", "--ignored=matching", "--untracked-files=all"], in: worktree),
            status.split(separator: "\0").allSatisfy(isRebuilt),
            // A small letter or S marks a file whose edits git was told not to report.
            let files = run(["ls-files", "-v", "-z"], in: worktree),
            files.split(separator: "\0").allSatisfy({ $0.first?.isUppercase == true && $0.first != "S" })
        else { return false }
        return run(["rev-list", "--max-count=1", "HEAD", "--not", "--remotes"], in: worktree) == ""
    }

    func remove(_ worktree: String, from repository: String) -> Bool {
        run(["worktree", "remove", "--", worktree], in: repository) != nil
    }

    private func isRebuilt(_ line: Substring) -> Bool {
        guard line.hasPrefix("!! ") else { return false }
        let name = (String(line.dropFirst(3)) as NSString).lastPathComponent
        return Self.rebuilt.contains(name) || name.hasSuffix(".tsbuildinfo")
    }

    private func run(_ words: [String], in folder: String) -> String? {
        let task = Process()
        let output = Pipe()
        task.executableURL = URL(filePath: program)
        task.arguments = ["-C", folder, "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"] + words
        task.environment = [
            "HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin", "LC_ALL": "C", "GIT_OPTIONAL_LOCKS": "0",
            "GIT_TERMINAL_PROMPT": "0",
        ]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        // waitUntilExit can miss the end of a short task and wait forever.
        let ended = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in ended.signal() }
        guard (try? task.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        ended.wait()
        return task.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}
