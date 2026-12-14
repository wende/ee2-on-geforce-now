// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "EE2OnGeForceNOW",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PoECore"),
        .executableTarget(name: "EE2OnGeForceNOW", dependencies: ["PoECore"]),
        .testTarget(name: "PoECoreTests", dependencies: ["PoECore"]),
        .testTarget(name: "EE2OnGeForceNOWTests", dependencies: ["EE2OnGeForceNOW", "PoECore"]),
    ]
)
