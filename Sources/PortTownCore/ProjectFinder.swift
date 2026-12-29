import Foundation

struct Project: Equatable {
    let name: String
    let place: String?
}

struct ProjectFinder: Sendable {
    let home: String

    private static let markers = [
        "package.json", "pyproject.toml", "requirements.txt", "manage.py", "go.mod", "Cargo.toml",
        "Package.swift", "Gemfile", "composer.json", "pom.xml", "build.gradle", "build.gradle.kts",
        "mix.exs", "deno.json",
    ]

    private static let outside = ["/", "/tmp", "/private", "/private/tmp", "/var", "/private/var", "/Users"]
    private static let systemRoots = ["/opt/", "/usr/", "/System/", "/Library/", "/Applications/", "/private/var/db/"]

    func project(in folder: String) -> Project? {
        guard isProjectFolder(folder) else { return nil }
        let parents = lineage(of: folder)
        if let root = parents.first(where: { exists(".git", in: $0) }) {
            return gitProject(root: root, folder: folder)
        }
        let root = parents.first { folder in Self.markers.contains { exists($0, in: folder) } } ?? folder
        guard UUID(uuidString: lastPart(root)) == nil else { return nil }
        return Project(name: lastPart(root), place: path(from: root, to: folder))
    }

    private func gitProject(root: String, folder: String) -> Project {
        let inside = path(from: root, to: folder)
        guard let main = mainRepository(ofWorktree: root) else {
            return Project(name: lastPart(root), place: inside)
        }
        let place = [lastPart(root), inside].compactMap(\.self).joined(separator: "/")
        return Project(name: lastPart(main), place: place)
    }

    private func mainRepository(ofWorktree root: String) -> String? {
        guard let link = try? String(contentsOfFile: root + "/.git", encoding: .utf8),
            link.hasPrefix("gitdir:"),
            let end = link.range(of: "/.git/worktrees/")
        else { return nil }
        let main = link[..<end.lowerBound].dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
        return main.isEmpty ? nil : main
    }

    private func isProjectFolder(_ folder: String) -> Bool {
        !folder.isEmpty
            && folder != home
            && !Self.outside.contains(folder)
            && !folder.hasPrefix(home + "/Library/")
            && !Self.systemRoots.contains { folder.hasPrefix($0) }
    }

    private func lineage(of folder: String) -> [String] {
        var folders: [String] = []
        var current = folder
        while current != home, !Self.outside.contains(current), !current.isEmpty {
            folders.append(current)
            current = (current as NSString).deletingLastPathComponent
        }
        return folders
    }

    private func path(from root: String, to folder: String) -> String? {
        folder == root ? nil : String(folder.dropFirst(root.count + 1))
    }

    private func exists(_ name: String, in folder: String) -> Bool {
        FileManager.default.fileExists(atPath: folder + "/" + name)
    }

    private func lastPart(_ path: String) -> String {
        (path as NSString).lastPathComponent
    }
}
