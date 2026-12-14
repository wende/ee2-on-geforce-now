// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PoEPriceCheck",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PoECore"),
        .executableTarget(name: "PoEPriceCheck", dependencies: ["PoECore"]),
        .testTarget(name: "PoECoreTests", dependencies: ["PoECore"]),
        .testTarget(name: "PoEPriceCheckTests", dependencies: ["PoEPriceCheck", "PoECore"]),
    ]
)
