import Darwin
import Foundation

public struct LeftoverFinder: Sendable {
    static let packagesRest: TimeInterval = 24 * 60 * 60
    static let worktreeRest: TimeInterval = 7 * 24 * 60 * 60
    static let cacheRest: TimeInterval = 60 * 60

    private static let locks = [
        "package-lock.json", "npm-shrinkwrap.json", "yarn.lock", "pnpm-lock.yaml", "bun.lock", "bun.lockb",
    ]

    private let home: String
    private let temporary: String
    private let smallest: Int64
    private let foldersInUse: @Sendable () -> [String]
    private let now: @Sendable () -> Date
    private let git = Git()

    public init() {
        self.init(home: NSHomeDirectory(), foldersInUse: ProcessReader.workingFolders)
    }

    init(
        home: String,
        temporary: String = "/private/tmp",
        smallest: Int64 = 100_000_000,
        foldersInUse: @escaping @Sendable () -> [String],
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.home = realPath(home) ?? home
        self.temporary = temporary
        self.smallest = smallest
        self.foldersInUse = foldersInUse
        self.now = now
    }

    @concurrent
    public func projects() async -> [Leftover] {
        var walk = FolderWalk()
        walk.walk(home, isHome: true)
        for repository in walk.repositories {
            for worktree in worktrees(of: repository) where !walk.roots.contains(worktree) { walk.walk(worktree) }
        }
        return leftovers(in: walk).map(measured).sorted { $0.size > $1.size }
    }

    @concurrent
    public func caches() async -> [Leftover] {
        cachesAtRest().map(measured).filter { $0.size >= min(smallest, 1_000_000) }.sorted { $0.size > $1.size }
    }

    @concurrent
    public func temporaryFolders() async -> [Leftover] {
        children(of: temporary)
            .filter { path in
                var info = stat()
                return !(path as NSString).lastPathComponent.hasPrefix("com.apple.")
                    && lstat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR && info.st_uid == getuid()
            }
            .map { path in
                measured(leftover(.temporary, (path as NSString).lastPathComponent, path: path, folders: [path]))
            }
            .filter { $0.size >= smallest }
            .sorted { $0.size > $1.size }
    }

    /// Looks again just before deleting: only what is still a leftover now is touched.
    @concurrent
    public func clear(_ old: Leftover) async -> ClearResult {
        guard old.kind.canBeCleared else { return .failed }
        var walk = FolderWalk()
        if old.kind != .cache { walk.walk(old.path) }
        let found = old.kind == .cache ? cachesAtRest() : leftovers(in: walk)
        guard let current = found.first(where: { $0.id == old.id }) else { return .nowInUse }
        if current.kind == .worktree {
            guard let git, let repository = link(of: current.path)?.repository else { return .failed }
            return git.remove(current.path, from: repository) ? .cleared : .failed
        }
        let folders = current.folders.filter(old.folders.contains)
        guard !folders.isEmpty else { return .nowInUse }
        let isDone = folders.map { (try? FileManager.default.removeItem(atPath: $0)) != nil }
        return isDone.allSatisfy(\.self) ? .cleared : .failed
    }

    private func leftovers(in walk: FolderWalk) -> [Leftover] {
        let used = Set(foldersInUse().compactMap { owner(of: $0, among: walk) })
        func rest(_ root: String) -> TimeInterval {
            guard !used.contains(root), let newest = walk.newest[root] else { return 0 }
            return now().timeIntervalSince(max(newest, lastGitMove(in: root) ?? .distantPast))
        }

        let old = walk.worktrees.filter { root in
            guard rest(root) >= Self.worktreeRest, let git, let link = link(of: root) else { return false }
            let holdsAnother = walk.roots.contains { $0.hasPrefix(root + "/") }
            return !holdsAnother && git.isSafeToRemove(root, folder: link.folder)
        }
        let packages = walk.packages.filter { folder in
            !walk.linkedPackages.contains { $0 == folder || $0.hasPrefix(folder + "/") }
        }
        let byRoot = Dictionary(grouping: packages) { owner(of: $0, among: walk) ?? parent(of: $0) }
        let idle = byRoot.compactMap { root, folders -> Leftover? in
            guard !old.contains(root), rest(root) >= Self.packagesRest else { return nil }
            let known = folders.filter { canBeInstalledAgain($0, root: root) }.sorted()
            guard !known.isEmpty else { return nil }
            if walk.roots.contains(root), git?.tracksPackages(in: root) != false { return nil }
            return project(.packages, root, folders: known)
        }
        return old.map { project(.worktree, $0, folders: [$0]) } + idle
    }

    private func owner(of path: String, among walk: FolderWalk) -> String? {
        var current = path
        while current.count > 1 {
            if walk.roots.contains(current) { return current }
            if walk.newest[current] != nil, !walk.roots.contains(where: { current.hasPrefix($0 + "/") }) {
                return current
            }
            current = parent(of: current)
        }
        return nil
    }

    private func canBeInstalledAgain(_ packages: String, root: String) -> Bool {
        var folder = parent(of: packages)
        guard exists("package.json", in: folder) else { return false }
        while true {
            if Self.locks.contains(where: { exists($0, in: folder) }) { return true }
            guard folder != root, folder.hasPrefix(root + "/") else { return false }
            folder = parent(of: folder)
        }
    }

    private func cachesAtRest() -> [Leftover] {
        let npm = home + "/.npm/_cacache"
        let yarn = home + "/Library/Caches/Yarn"
        let pnpm = home + "/Library/pnpm/store"
        // Newer pnpm runs projects straight from the "links" in its store.
        let stores = children(of: pnpm).filter { !exists("links", in: $0) }.sorted()
        return [("npm", npm, [npm]), ("Yarn", yarn, [yarn]), ("pnpm", pnpm, stores)].compactMap { name, path, folders in
            guard let newest = folders.flatMap({ [$0] + children(of: $0) }).compactMap(changed).max(),
                now().timeIntervalSince(newest) >= Self.cacheRest
            else { return nil }
            return leftover(.cache, name, path: path, folders: folders)
        }
    }

    private func worktrees(of repository: String) -> [String] {
        children(of: repository + "/.git/worktrees").compactMap { folder in
            guard let link = try? String(contentsOfFile: folder + "/gitdir", encoding: .utf8) else { return nil }
            return realPath(parent(of: link.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
    }

    private func link(of worktree: String) -> (folder: String, repository: String)? {
        guard let text = try? String(contentsOfFile: worktree + "/.git", encoding: .utf8), text.hasPrefix("gitdir:")
        else { return nil }
        let folder = text.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let end = folder.range(of: "/.git/worktrees/", options: .backwards) else { return nil }
        return (folder, String(folder[..<end.lowerBound]))
    }

    private func lastGitMove(in root: String) -> Date? {
        let folder = link(of: root)?.folder ?? root + "/.git"
        return [folder + "/HEAD", folder + "/logs/HEAD"].compactMap(changed).max()
    }

    private func project(_ kind: LeftoverKind, _ root: String, folders: [String]) -> Leftover {
        let project = ProjectFinder(home: home).project(in: root)
        return leftover(
            kind, project?.name ?? (root as NSString).lastPathComponent, place: project?.place, path: root,
            folders: folders)
    }

    private func leftover(
        _ kind: LeftoverKind, _ name: String, place: String? = nil, path: String, folders: [String]
    ) -> Leftover {
        Leftover(kind: kind, name: name, place: place, path: path, folders: folders, size: 0)
    }

    private func measured(_ item: Leftover) -> Leftover {
        Leftover(
            kind: item.kind, name: item.name, place: item.place, path: item.path, folders: item.folders,
            size: item.folders.map(FolderWalk.size).reduce(0, +))
    }

    private func children(of folder: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).map { folder + "/" + $0 }
    }

    private func changed(_ path: String) -> Date? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec))
    }

    private func exists(_ name: String, in folder: String) -> Bool {
        FileManager.default.fileExists(atPath: folder + "/" + name)
    }

    private func parent(of path: String) -> String { (path as NSString).deletingLastPathComponent }
}
