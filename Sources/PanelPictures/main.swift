import AppKit
import ImageIO
import PortTownUI
import SwiftUI

let five = [
    ToyHouse("tea-shop", 3000), ToyHouse("recipe-box", 5173), ToyHouse("Postgres", 5432, isDatabase: true),
    ToyHouse("bird-radio", 8080), ToyHouse("old-blog", 4000, isRunning: false),
]
let twelve =
    five + [
        ToyHouse("night-market", 3001), ToyHouse("Redis", 6379, isDatabase: true), ToyHouse("map-club", 8000),
        ToyHouse("seed-bank", 5174), ToyHouse("lost-socks", 3002), ToyHouse("pen-pals", 4321, isRunning: false),
        ToyHouse("rain-log", 9000),
    ]
let scale: CGFloat = 3
let studio = ToyStudio(scale: scale)
let runningBar = HouseBar(actions: [.open, .switchOff])

@MainActor func picture(_ panel: TownPanel, isDark: Bool, scale: CGFloat, hasShadow: Bool = true) -> CGImage {
    let desk = Color(white: isDark ? 0.09 : 0.94)
    let view =
        panel
        .compositingGroup()
        .shadow(color: .black.opacity(!hasShadow ? 0 : isDark ? 0.5 : 0.14), radius: 14, y: 6)
        .padding(28)
        .background(desk)
        .environment(\.colorScheme, isDark ? .dark : .light)
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    return renderer.cgImage!
}

@MainActor func save(_ frames: [CGImage], _ file: URL, type: String, delay: Double = 0) {
    let output = CGImageDestinationCreateWithURL(file as CFURL, type as CFString, frames.count, nil)!
    let loop = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
    let pace = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]]
    if frames.count > 1 { CGImageDestinationSetProperties(output, loop as CFDictionary) }
    for frame in frames { CGImageDestinationAddImage(output, frame, frames.count > 1 ? pace as CFDictionary : nil) }
    guard CGImageDestinationFinalize(output) else { fatalError("Could not save \(file.path)") }
}

@MainActor func switchOff(at time: Double) async -> CGImage {
    let press = 1.0
    let since = time - press - 0.12
    var houses = five
    houses[0].isRunning = since < 0.3
    let moment = await studio.moment(of: houses[0], pose: .switchingOff(at: since), isDark: false)
    let panel = TownPanel(
        houses: houses, selected: houses[0].id, bar: since < 0.3 ? runningBar : HouseBar(status: "Switched off"),
        moments: [houses[0].id: moment!], pressed: time >= press && since < 0.05 ? .switchOff : nil, studio: studio)
    return picture(panel, isDark: false, scale: 2, hasShadow: false)
}

let folder = URL(filePath: CommandLine.arguments.dropFirst().first ?? "pictures")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let panels: [(String, [ToyHouse], ToyHouse.ID?)] = [
    ("5-houses", five, nil), ("1-house", [five[0]], nil), ("12-houses", twelve, nil), ("empty", [], nil),
    ("selected", five, five[1].id),
]
for (name, houses, selected) in panels {
    for isDark in [false, true] {
        await studio.prepare(houses, isDark: isDark)
        let panel = TownPanel(houses: houses, selected: selected, bar: selected.map { _ in runningBar }, studio: studio)
        let image = picture(panel, isDark: isDark, scale: scale)
        save([image], folder.appending(path: "\(name)-\(isDark ? "dark" : "light").png"), type: "public.png")
    }
}
if CommandLine.arguments.contains("--moving") {
    var frames: [CGImage] = []
    for frame in 0..<60 { frames.append(await switchOff(at: Double(frame) / 20)) }
    save(frames, folder.appending(path: "switch-off.gif"), type: "com.compuserve.gif", delay: 0.05)
}
