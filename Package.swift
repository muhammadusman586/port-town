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
        .target(name: "PortTownUI"),
        .executableTarget(name: "PanelPictures", dependencies: ["PortTownUI"]),
        .executableTarget(name: "TestServer"),
        .testTarget(name: "PortTownCoreTests", dependencies: ["PortTownCore", "TestServer"]),
    ]
)
