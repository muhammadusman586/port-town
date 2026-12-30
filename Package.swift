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
        .target(name: "PortTownUI", dependencies: ["PortTownCore"]),
        .executableTarget(name: "PortTown", dependencies: ["PortTownUI"]),
        .executableTarget(name: "TryPortTown", dependencies: ["PortTownCore", "PortTownUI", "TestServer"]),
        .executableTarget(name: "PanelPictures", dependencies: ["PortTownUI"]),
        .executableTarget(name: "IconMaker", dependencies: ["PortTownUI"]),
        .executableTarget(name: "TestServer"),
        .testTarget(name: "PortTownCoreTests", dependencies: ["PortTownCore", "TestServer"]),
        .testTarget(name: "PortTownUITests", dependencies: ["PortTownCore", "PortTownUI"]),
    ]
)
