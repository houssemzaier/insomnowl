// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Insomnowl",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "Core"),
        .executableTarget(name: "Insomnowl", dependencies: ["Core"]),
        .executableTarget(name: "insomnowl-helper", dependencies: ["Core"], path: "Sources/Helper"),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
    ]
)
