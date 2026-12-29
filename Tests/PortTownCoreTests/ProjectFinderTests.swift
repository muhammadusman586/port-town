import Foundation
import Testing

@testable import PortTownCore

@Suite struct ProjectFinderTests {
    private let temporary: TemporaryFolder
    private let finder = ProjectFinder(home: "/Users/sam")

    init() throws { temporary = try TemporaryFolder() }

    @Test func nearestRepositoryGivesTheName() throws {
        try temporary.folder("shop/.git")
        let web = try temporary.folder("shop/apps/web")
        try temporary.file("shop/apps/web/package.json")
        #expect(finder.project(in: web) == Project(name: "shop", place: "apps/web"))
    }

    @Test func worktreeUsesTheMainRepositoryName() throws {
        let web = try temporary.folder("shop-wt/new-cart/web")
        try temporary.file("shop-wt/new-cart/.git", "gitdir: /Users/sam/code/shop/.git/worktrees/new-cart\n")
        #expect(finder.project(in: web) == Project(name: "shop", place: "new-cart/web"))
    }

    @Test func packageFileMarksAProjectWithoutGit() throws {
        let source = try temporary.folder("notes/src")
        try temporary.file("notes/pyproject.toml")
        #expect(finder.project(in: source) == Project(name: "notes", place: "src"))
    }

    @Test func plainFolderIsNamedAfterItself() throws {
        let plain = try temporary.folder("sketches")
        #expect(finder.project(in: plain) == Project(name: "sketches", place: nil))
    }

    @Test(arguments: ["", "/", "/Users/sam", "/tmp", "/opt/homebrew/var", "/Users/sam/Library/Caches/x"])
    func notAProject(_ folder: String) {
        #expect(finder.project(in: folder) == nil)
    }

    @Test func randomFolderNameIsNotAName() throws {
        let random = try temporary.folder(UUID().uuidString)
        #expect(finder.project(in: random) == nil)
    }
}
