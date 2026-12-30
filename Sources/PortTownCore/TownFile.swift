import Foundation

struct SavedHouse: Codable {
    let name: String
    let place: String?
    let kind: ServerKind
    let port: UInt16
    let folder: String
    let container: String?
    let lastSeen: Date

    init(_ house: TownHouse) {
        name = house.name
        place = house.place
        kind = house.kind
        port = house.port
        folder = house.folder
        container = house.container
        lastSeen = house.lastSeen
    }
}

struct TownFile: Sendable {
    let url: URL

    func load() -> [TownHouse] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let data = try? Data(contentsOf: url),
            let saved = try? decoder.decode([SavedHouse].self, from: data)
        else { return [] }
        return saved.map { TownHouse($0) }
    }

    func save(_ houses: [TownHouse]) -> Bool {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(houses.map { SavedHouse($0) }).write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
