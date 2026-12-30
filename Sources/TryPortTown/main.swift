import AppKit
import PortTownCore
import PortTownUI

let town = try Neighbourhood()
try town.start("tea-shop", 43000)
try town.start("recipe-box", 43173)
try town.start("data", 45432, program: "postgres")
try town.start("bird-radio", 48080, mode: "stubborn")
try town.start("old-blog", 48800, mode: "watcher")

let words = CommandLine.arguments.dropFirst()
if words.contains("--many") {
    let names = ["night-market", "map-club", "seed-bank", "lost-socks", "pen-pals", "rain-log", "moon-post"]
    try town.start("a-very-long-project-name-that-never-ends", 43100)
    for number in 0..<21 {
        try town.start(names[number % 7] + (number < 7 ? "" : "-\(number / 7 + 1)"), UInt16(43101 + number))
    }
}

let app = NSApplication.shared
var daysLater = 0.0
let portTown = PortTownApp(
    world: town.world, memory: TownMemory(file: town.file), space: .madeUp,
    now: { Date() + daysLater * 24 * 60 * 60 })
app.setActivationPolicy(.accessory)
app.delegate = portTown
let ending = NotificationCenter.default.addObserver(
    forName: NSApplication.willTerminateNotification, object: nil, queue: .main
) { _ in MainActor.assumeIsolated { town.leave() } }

if let index = words.firstIndex(of: "--pictures"), words.indices.contains(index + 1) {
    let folder = URL(filePath: words[index + 1])
    Task {
        let tour = Tour(portTown, folder: folder, isMany: words.contains("--many"))
        if words.contains("--rest") {
            await tour.rest()
        } else if words.contains("--menu-bar") {
            await tour.visitMenuBar()
        } else if words.contains("--space") {
            await tour.visitSpace()
        } else {
            await tour.walk()
        }
        app.terminate(nil)
    }
}
app.run()
