// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LionPlay",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "LionPlay", targets: ["Controller"]),
        .executable(name: "LionPlayHost", targets: ["Bridge"]),
        .executable(name: "CoreChecks", targets: ["CoreChecks"])
    ],
    targets: [
        .target(name: "Shared"),
        .executableTarget(name: "Controller", dependencies: ["Shared"]),
        .executableTarget(name: "Bridge", dependencies: ["Shared"]),
        .executableTarget(name: "CoreChecks", dependencies: ["Shared"], path: "Tests/SharedTests")
    ]
)
