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
let docker = [
    ToyHouse("tea-shop", 3000), ToyHouse("tea-shop", 5432, isDatabase: true, isContainer: true),
    ToyHouse("bird-radio", 8080, isContainer: true), ToyHouse("map-club", 8000, isContainer: true),
    ToyHouse("pen-pals", 4321, isRunning: false, isContainer: true),
]
let scale: CGFloat = 3
let studio = ToyStudio(scale: scale)
let runningBar = HouseBar(actions: [.open, .switchOff])

@MainActor func picture(
    _ panel: TownPanel, isDark: Bool, scale: CGFloat, hasShadow: Bool = true, height: CGFloat? = nil
) -> CGImage {
    let desk = Color(white: isDark ? 0.09 : 0.94)
    let view =
        panel
        .compositingGroup()
        .shadow(color: .black.opacity(!hasShadow ? 0 : isDark ? 0.5 : 0.14), radius: 14, y: 6)
        .frame(height: height, alignment: .top)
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

/// Six seconds that loop: tea-shop starts, gets chosen, and is switched off again.
@MainActor func story(at time: Double) async -> CGImage {
    let (wakes, chosen, press) = (1.0, 2.8, 3.9)
    let off = time - press - 0.12
    var houses = five
    houses[4].isRunning = true
    houses[0].isRunning = time > wakes + 0.3 && off < 0.3
    let pose = time < chosen ? ToyPose.switchingOn(at: time - wakes) : .switchingOff(at: off)
    let moment = await studio.moment(of: houses[0], pose: pose, isDark: false)
    let bar = off < 0.3 ? runningBar : HouseBar(status: "Switched off", actions: [.forget])
    let panel = TownPanel(
        houses: houses, selected: time > chosen ? houses[0].id : nil, bar: time > chosen ? bar : nil,
        moments: [houses[0].id: moment!], pressed: time >= press && off < 0.05 ? .switchOff : nil,
        smoke: .at(time), studio: studio)
    let height = TownPanel.cellHeight + 22 + 46
    return picture(panel, isDark: false, scale: 2, hasShadow: false, height: height)
}

let folder = URL(filePath: CommandLine.arguments.dropFirst().first ?? "pictures")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let panels: [(String, [ToyHouse], ToyHouse.ID?)] = [
    ("5-houses", five, nil), ("1-house", [five[0]], nil), ("12-houses", twelve, nil), ("empty", [], nil),
    ("selected", five, five[1].id), ("docker", docker, nil),
]
for (name, houses, selected) in panels {
    for isDark in [false, true] {
        await studio.prepare(houses, isDark: isDark)
        let panel = TownPanel(
            houses: houses, selected: selected, bar: selected.map { _ in runningBar }, smoke: .at(0), studio: studio)
        let image = picture(panel, isDark: isDark, scale: scale)
        save([image], folder.appending(path: "\(name)-\(isDark ? "dark" : "light").png"), type: "public.png")
    }
}
if CommandLine.arguments.contains("--moving") {
    var frames: [CGImage] = []
    for frame in 0..<120 { frames.append(await story(at: Double(frame) / 20)) }
    save(frames, folder.appending(path: "town.gif"), type: "com.compuserve.gif", delay: 0.05)
}
