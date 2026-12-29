// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PortTown",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PortTownCore", targets: ["PortTownCore"])
    ],
    targets: [
        .target(name: "PortTownCore"),
        .target(name: "PortTownArt"),
        .executableTarget(name: "TestServer"),
        .executableTarget(name: "TownPictures", dependencies: ["PortTownArt"]),
        .testTarget(name: "PortTownCoreTests", dependencies: ["PortTownCore", "TestServer"]),
    ]
)
