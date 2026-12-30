import CoreGraphics
import Observation

@MainActor
@Observable
public final class ToyStudio {
    public static let size = ToyDarkroom.size
    nonisolated static let smokeRoom: CGFloat = 20

    private struct Shot: Hashable {
        let design: [Int]?
        let light: Double
        let isDark: Bool
    }

    @ObservationIgnored private let darkroom: ToyDarkroom
    @ObservationIgnored private let limit: Int
    @ObservationIgnored private var recent: [Shot] = []
    @ObservationIgnored private var waiting: [Shot: Task<Void, Never>] = [:]
    private var photos: [Shot: CGImage] = [:]

    public init(scale: CGFloat, limit: Int = 96) {
        darkroom = ToyDarkroom(scale: scale)
        self.limit = limit
    }

    var photoCount: Int { photos.count }

    public func photo(of house: ToyHouse?, isLit: Bool, isDark: Bool) -> CGImage? {
        let shot = Shot(design: house?.design, light: isLit ? 1 : 0, isDark: isDark)
        guard let photo = photos[shot] else {
            develop(shot, house)
            return nil
        }
        touch(shot)
        return photo
    }

    public func prepare(_ houses: [ToyHouse], isDark: Bool) async {
        let wanted = houses.map { ($0 as ToyHouse?, $0.isRunning) } + [(nil, true)]
        for (house, isLit) in wanted {
            _ = photo(of: house, isLit: isLit, isDark: isDark)
            await waiting[Shot(design: house?.design, light: isLit ? 1 : 0, isDark: isDark)]?.value
        }
    }

    public func moment(of house: ToyHouse, pose: ToyPose, isDark: Bool) async -> CGImage? {
        await darkroom.take(house, pose: pose, isDark: isDark)
    }

    private func develop(_ shot: Shot, _ house: ToyHouse?) {
        guard waiting[shot] == nil else { return }
        waiting[shot] = Task {
            let photo = await darkroom.take(house, pose: ToyPose(light: shot.light), isDark: shot.isDark)
            waiting[shot] = nil
            guard let photo else { return }
            touch(shot)
            while recent.count > limit { photos[recent.removeFirst()] = nil }
            photos[shot] = photo
        }
    }

    private func touch(_ shot: Shot) {
        guard recent.last != shot else { return }
        recent.removeAll { $0 == shot }
        recent.append(shot)
    }
}
