import Darwin
import Foundation

/// One pass over a folder. It never follows links or leaves the disk.
struct FolderWalk {
    private(set) var repositories: Set<String> = []
    private(set) var worktrees: Set<String> = []
    private(set) var packages: [String] = []
    private(set) var linkedPackages: Set<String> = []
    /// The newest change below each project, without its packages or the projects inside it.
    private(set) var newest: [String: Date] = [:]

    private static let personal: Set<String> = [
        "Library", "Applications", "Downloads", "Movies", "Music", "Pictures", "Public",
    ]

    var roots: Set<String> { repositories.union(worktrees) }

    private struct Level {
        var newest: Date
        var isRoot = false
        var hasPackages = false
    }

    mutating func walk(_ folder: String, isHome: Bool = false) {
        var levels: [Level] = []
        // Millions of files pass here, so a path becomes a String only when it is kept.
        Self.visit(folder) { entry in
            let depth = Int(entry.pointee.fts_level)
            let start = entry.pointee.fts_path!
            let name = start + Int(entry.pointee.fts_pathlen) - Int(entry.pointee.fts_namelen)
            let isGit = strcmp(name, ".git") == 0
            let isPackages = strcmp(name, "node_modules") == 0
            var path: String { String(cString: start) }
            var parent: String { (path as NSString).deletingLastPathComponent }
            switch Int32(entry.pointee.fts_info) {
            case FTS_D:
                if isGit, !levels.isEmpty {
                    repositories.insert(parent)
                    levels[levels.count - 1].isRoot = true
                }
                if isPackages, !levels.isEmpty {
                    packages.append(path)
                    levels[levels.count - 1].hasPackages = true
                }
                let isPersonal =
                    isHome && depth == 1 && (name.pointee == 46 || Self.personal.contains(String(cString: name)))
                if isGit || isPackages || isPersonal { return false }
                levels.append(Level(newest: Self.changed(entry)))
            case FTS_DP:
                // Skipped folders come back here too, but never got a level.
                guard levels.count == depth + 1, let level = levels.popLast() else { break }
                if level.isRoot || level.hasPackages { newest[path] = level.newest }
                if !level.isRoot { Self.note(level.newest, in: &levels) }
            case FTS_DNR:
                if levels.count == depth + 1 { levels.removeLast() }
            case FTS_SL, FTS_SLNONE:
                if isPackages, let target = realPath(path) { linkedPackages.insert(target) }
            case FTS_F:
                if isGit, !levels.isEmpty {
                    worktrees.insert(parent)
                    levels[levels.count - 1].isRoot = true
                }
                if strcmp(name, ".DS_Store") != 0 { Self.note(Self.changed(entry), in: &levels) }
            default: break
            }
            return true
        }
    }

    private static func note(_ date: Date, in levels: inout [Level]) {
        guard let last = levels.indices.last, levels[last].newest < date else { return }
        levels[last].newest = date
    }

    /// What deleting the folder gives back. A file with a second name elsewhere stays on the disk.
    static func size(of folder: String) -> Int64 {
        var blocks: Int64 = 0
        visit(folder) { entry in
            let kind = Int32(entry.pointee.fts_info)
            if kind != FTS_DP, let info = entry.pointee.fts_statp, kind == FTS_D || info.pointee.st_nlink == 1 {
                blocks += info.pointee.st_blocks
            }
            return true
        }
        return blocks * 512
    }

    private static func changed(_ entry: UnsafeMutablePointer<FTSENT>) -> Date {
        Date(timeIntervalSince1970: TimeInterval(entry.pointee.fts_statp.pointee.st_mtimespec.tv_sec))
    }

    /// Return false to stay out of a folder.
    private static func visit(_ folder: String, _ look: (UnsafeMutablePointer<FTSENT>) -> Bool) {
        guard let start = strdup(folder) else { return }
        defer { free(start) }
        var paths: [UnsafeMutablePointer<CChar>?] = [start, nil]
        guard let tree = fts_open(&paths, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return }
        defer { fts_close(tree) }
        while !Task.isCancelled, let entry = fts_read(tree) {
            if !look(entry) { fts_set(tree, entry, FTS_SKIP) }
        }
    }
}

func realPath(_ path: String) -> String? {
    guard let real = realpath(path, nil) else { return nil }
    defer { free(real) }
    return String(cString: real)
}
