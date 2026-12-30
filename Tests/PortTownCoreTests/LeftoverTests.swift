import Foundation
import Testing

@testable import PortTownCore

@Suite(.serialized) struct LeftoverTests {
    private static let day: TimeInterval = 24 * 60 * 60
    private let temporary: TemporaryFolder
    private var home: String { temporary.path + "/home" }

    init() throws {
        temporary = try TemporaryFolder()
        try temporary.folder("home")
    }

    private func finder(daysLater: Double = 8, inUse: [String] = []) -> LeftoverFinder {
        LeftoverFinder(
            home: home, temporary: temporary.path + "/tmp", smallest: 1, pathsInUse: { inUse },
            now: { Date() + daysLater * Self.day })
    }

    private func has(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }

    @discardableResult
    private func project(_ name: String, lock: Bool = true) throws -> String {
        let folder = try temporary.folder("home/" + name)
        try temporary.folder("home/\(name)/node_modules/left-pad")
        try temporary.file("home/\(name)/node_modules/left-pad/index.js", "module.exports = 1")
        try temporary.file("home/\(name)/package.json", "{}")
        if lock { try temporary.file("home/\(name)/package-lock.json", "{}") }
        return folder
    }

    private func git(_ words: String..., in folder: String) throws {
        let task = Process()
        task.executableURL = URL(filePath: "/usr/bin/git")
        task.arguments =
            [
                "-C", folder, "-c", "user.name=Sam", "-c", "user.email=sam@example.com", "-c", "commit.gpgsign=false",
                "-c", "core.hooksPath=/dev/null",
            ] + words
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        let ended = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in ended.signal() }
        try task.run()
        ended.wait()
        try #require(task.terminationStatus == 0, "git \(words)")
    }

    /// A pushed repository with one worktree that has packages in it.
    private func shopWithWorktree() throws -> (shop: String, worktree: String) {
        let shop = try project("shop")
        try temporary.file("home/shop/.gitignore", "node_modules\n.env\n")
        let remote = try temporary.folder("remote.git")
        try git("init", "--bare", in: remote)
        try git("init", "-b", "main", in: shop)
        try git("add", ".", in: shop)
        try git("commit", "-m", "start", in: shop)
        try git("remote", "add", "origin", remote, in: shop)
        try git("push", "origin", "main", in: shop)
        try git("worktree", "add", "-b", "cart", home + "/shop-wt/cart", in: shop)
        try temporary.folder("home/shop-wt/cart/node_modules/left-pad")
        return (shop, home + "/shop-wt/cart")
    }

    private func worktrees(_ finder: LeftoverFinder) async -> [String] {
        await finder.projects().filter { $0.kind == .worktree }.map(\.path)
    }

    // MARK: Packages

    @Test func idlePackagesAreFoundAndOnlyTheyAreDeleted() async throws {
        let notes = try project("notes")
        let found = await finder().projects()
        #expect(found.map(\.path) == [notes])
        #expect(found.first?.kind == .packages)
        #expect((found.first?.size ?? 0) > 0)
        #expect(await finder().clear(try #require(found.first)) == .cleared)
        #expect(!has(notes + "/node_modules"))
        #expect(has(notes + "/package.json"))
    }

    @Test func packagesTouchedTodayStay() async throws {
        try project("notes")
        #expect(await finder(daysLater: 0.9).projects().isEmpty)
    }

    @Test func packagesStayWhileAProcessWorksInTheProject() async throws {
        let notes = try project("notes")
        let source = try temporary.folder("home/notes/src")
        #expect(await finder(inUse: [source]).projects().isEmpty)
        let found = try #require(await finder().projects().first)
        #expect(await finder(inUse: [source]).clear(found) == .nowInUse)
        #expect(has(notes + "/node_modules"))
    }

    @Test(arguments: ["", "--config="])
    func packagesStayWhileAnAppStartedElsewhereUsesThem(_ option: String) async throws {
        let notes = try project("notes")
        let found = try #require(await finder().projects().first)
        let app = Process()
        app.executableURL = URL(filePath: "/bin/sh")
        app.arguments = ["-c", "read line", "app", option + notes + "/package.json"]
        app.currentDirectoryURL = URL(filePath: "/")
        app.standardInput = Pipe()
        try app.run()
        defer { app.terminate() }
        let real = LeftoverFinder(
            home: home, smallest: 1, pathsInUse: ProcessReader.pathsInUse, now: { Date() + 8 * Self.day })
        #expect(await real.projects().isEmpty)
        #expect(await real.clear(found) == .nowInUse)
        #expect(has(notes + "/node_modules"))
    }

    @Test func packagesWithoutALockFileStay() async throws {
        try project("notes", lock: false)
        #expect(await finder().projects().isEmpty)
    }

    @Test func packagesAnotherProjectLinksToStay() async throws {
        let notes = try project("notes")
        let copy = try temporary.folder("home/copy")
        try FileManager.default.createSymbolicLink(
            atPath: copy + "/node_modules", withDestinationPath: notes + "/node_modules")
        #expect(await finder().projects().isEmpty)
    }

    @Test func packagesKeptInGitStay() async throws {
        let notes = try project("notes")
        try git("init", in: notes)
        try git("add", "-f", ".", in: notes)
        #expect(await finder().projects().isEmpty)
    }

    @Test func workspacePackagesAreOneItem() async throws {
        let shop = try project("shop")
        try git("init", in: shop)
        try project("shop/apps/web", lock: false)
        let found = await finder().projects()
        #expect(found.map(\.path) == [shop])
        #expect(found.first?.folders == [shop + "/apps/web/node_modules", shop + "/node_modules"])
    }

    @Test func personalFoldersAreNotSearched() async throws {
        try project("Library/app")
        try project("Downloads/app")
        try project(".tool/app")
        #expect(await finder().projects().isEmpty)
    }

    @Test func aFileWithASecondNameFreesNothing() throws {
        let notes = try project("notes")
        let file = notes + "/node_modules/left-pad/index.js"
        let before = FolderWalk.size(of: notes)
        try FileManager.default.linkItem(atPath: file, toPath: temporary.path + "/store.js")
        #expect(FolderWalk.size(of: notes) < before)
    }

    // MARK: Worktrees

    @Test func finishedWorktreeIsRemovedAndTheRepositoryStays() async throws {
        let (shop, worktree) = try shopWithWorktree()
        let found = await finder().projects()
        let item = try #require(found.first { $0.kind == .worktree })
        #expect(item.path == worktree)
        #expect(item.name == "shop")
        #expect(await finder().clear(item) == .cleared)
        #expect(!has(worktree))
        #expect(has(shop + "/package.json"))
    }

    @Test func worktreeUsedThisWeekOffersOnlyItsPackages() async throws {
        let (_, worktree) = try shopWithWorktree()
        let found = await finder(daysLater: 3).projects()
        #expect(found.first { $0.path == worktree }?.kind == .packages)
        #expect(!found.contains { $0.kind == .worktree })
    }

    @Test func worktreeOutsideHomeIsFound() async throws {
        let (shop, _) = try shopWithWorktree()
        try git("worktree", "add", "-b", "far", temporary.path + "/far", in: shop)
        #expect(await worktrees(finder()).contains(temporary.path + "/far"))
    }

    @Test(arguments: ["package.json", "new.txt", ".env"])
    func worktreeWithWorkInItStays(_ file: String) async throws {
        let (_, worktree) = try shopWithWorktree()
        let item = try #require(await finder().projects().first { $0.kind == .worktree })
        try temporary.file("home/shop-wt/cart/" + file, "work")
        #expect(await worktrees(finder()).isEmpty)
        #expect(await finder().clear(item) == .nowInUse)
        #expect(has(worktree + "/" + file))
    }

    @Test func worktreeWithHiddenEditsStays() async throws {
        let (_, worktree) = try shopWithWorktree()
        try git("update-index", "--assume-unchanged", "package.json", in: worktree)
        try temporary.file("home/shop-wt/cart/package.json", "work")
        #expect(await worktrees(finder()).isEmpty)
    }

    @Test func worktreeWithUnpushedCommitsStays() async throws {
        let (_, worktree) = try shopWithWorktree()
        try git("commit", "--allow-empty", "-m", "more", in: worktree)
        #expect(await worktrees(finder()).isEmpty)
    }

    @Test func lockedWorktreeStays() async throws {
        let (shop, worktree) = try shopWithWorktree()
        try git("worktree", "lock", worktree, in: shop)
        #expect(await worktrees(finder()).isEmpty)
    }

    @Test func worktreeInUseStays() async throws {
        let (_, worktree) = try shopWithWorktree()
        #expect(await worktrees(finder(inUse: [worktree])).isEmpty)
    }

    // MARK: Caches and temporary folders

    @Test func restingCachesAreCleared() async throws {
        let cache = try temporary.folder("home/.npm/_cacache")
        try temporary.file("home/.npm/_cacache/tea", "tea")
        #expect(await finder(daysLater: 0).caches().isEmpty)
        let found = try #require(await finder().caches().first)
        #expect(found.name == "npm")
        #expect(await finder().clear(found) == .cleared)
        #expect(!has(cache))
    }

    @Test func pnpmStoreThatProjectsRunFromStays() async throws {
        try temporary.folder("home/Library/pnpm/store/v11/links")
        try temporary.file("home/Library/pnpm/store/v11/tea", "tea")
        #expect(await finder().caches().isEmpty)
        let old = try temporary.folder("home/Library/pnpm/store/v10")
        try temporary.file("home/Library/pnpm/store/v10/tea", "tea")
        #expect(await finder().caches().map(\.folders) == [[old]])
    }

    @Test func temporaryFoldersAreShownButNeverDeleted() async throws {
        let sketches = try temporary.folder("tmp/sketches")
        try temporary.file("tmp/sketches/tea", "tea")
        let found = try #require(await finder().temporaryFolders().first)
        #expect(found.path == sketches)
        #expect(await finder().clear(found) == .failed)
        #expect(has(sketches + "/tea"))
    }

    @Test func thisProcessIsSeenAtWork() {
        #expect(ProcessReader.pathsInUse().contains(FileManager.default.currentDirectoryPath))
    }
}
