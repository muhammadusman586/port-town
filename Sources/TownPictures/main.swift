import CoreGraphics
import Foundation
import ImageIO
import PortTownArt

let few = [
    House("tea-shop", 3000), House("recipe-box", 5173), House("Postgres", 5432, kind: .database),
    House("bird-radio", 8080), House("old-blog", 4000, isRunning: false),
]
let many =
    few + [
        House("night-market", 3001), House("Redis", 6379, kind: .database), House("map-club", 8000),
        House("pen-pals", 4321, isRunning: false), House("seed-bank", 5174), House("lost-socks", 3002),
        House("tide-clock", 8787), House("MongoDB", 27017, kind: .database), House("book-swap", 4200),
        House("rain-log", 9000),
    ]
let states = [
    House("running", 3000), House("stopped", 4000, isRunning: false),
    House("database", 5432, kind: .database), House("selected", 5173),
]
let towns: [(String, Town)] = [
    ("empty", Town([])),
    ("1-house", Town([House("tea-shop", 3000)])),
    ("5-houses", Town(few)),
    ("15-houses", Town(many)),
    ("states", Town(states, selected: 3, isSingleRow: true)),
]
let looks: [any TownLook] = [NightHarbour(), Porcelain()]

@MainActor func picture(_ look: any TownLook, _ town: Town, scale: CGFloat, time: Double) -> CGImage {
    let size = look.size(for: town)
    let context = CGContext(
        data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: size.height * scale)
    context.scaleBy(x: scale, y: -scale)
    look.draw(town, on: Easel(context: context, scale: scale), time: time)
    return context.makeImage()!
}

@MainActor func save(_ frames: [CGImage], _ file: URL, type: String, delay: Double = 0) {
    let output = CGImageDestinationCreateWithURL(file as CFURL, type as CFString, frames.count, nil)!
    let loop = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
    let pace = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]]
    if frames.count > 1 { CGImageDestinationSetProperties(output, loop as CFDictionary) }
    for frame in frames { CGImageDestinationAddImage(output, frame, frames.count > 1 ? pace as CFDictionary : nil) }
    guard CGImageDestinationFinalize(output) else { fatalError("Could not save \(file.path)") }
}

let folder = URL(filePath: CommandLine.arguments.dropFirst().first ?? "pictures")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for look in looks {
    for (name, town) in towns {
        let start = Date()
        let image = picture(look, town, scale: 2.5, time: 0.6)
        save([image], folder.appending(path: "\(look.name)-\(name).png"), type: "public.png")
        print(look.name, name, image.width, image.height, Int(Date().timeIntervalSince(start) * 1000), "ms")
    }
    guard CommandLine.arguments.contains("--moving") else { continue }
    let frames = (0..<48).map { picture(look, Town(few), scale: 1.5, time: Double($0) / 12) }
    save(frames, folder.appending(path: "\(look.name)-moving.gif"), type: "com.compuserve.gif", delay: 1 / 12)
}
