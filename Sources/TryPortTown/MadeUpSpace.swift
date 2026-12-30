import PortTownCore
import PortTownUI

extension SpaceWorld {
    /// Made-up leftovers. Clearing them touches nothing.
    static var madeUp: SpaceWorld {
        func item(_ kind: LeftoverKind, _ megabytes: Int64, _ name: String, _ place: String? = nil) -> Leftover {
            let path = "/made-up/" + [name, place].compactMap(\.self).joined(separator: "/")
            return Leftover(kind: kind, name: name, place: place, path: path, folders: [], size: megabytes * 1_000_000)
        }
        let items = [
            item(.packages, 943, "tea-shop"), item(.packages, 612, "recipe-box", "new-search"),
            item(.packages, 388, "night-market"), item(.worktree, 1210, "tea-shop", "fix-cart"),
            item(.worktree, 274, "bird-radio", "try-player"), item(.cache, 2140, "npm"), item(.cache, 860, "pnpm"),
            item(.temporary, 4300, "sketches"),
        ]
        return SpaceWorld(
            find: [{ items }],
            clear: { _ in
                try? await Task.sleep(for: .milliseconds(300))
                return .cleared
            })
    }
}
