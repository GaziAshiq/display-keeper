// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "display-keeper",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "DisplayKeeperCore"),
        .executableTarget(name: "display-keeper", dependencies: ["DisplayKeeperCore"]),
        .testTarget(name: "DisplayKeeperCoreTests", dependencies: ["DisplayKeeperCore"]),
    ]
)
