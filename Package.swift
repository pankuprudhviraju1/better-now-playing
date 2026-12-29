// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BetterNowPlaying",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "BetterNowPlaying", targets: ["Controller"]),
        .executable(name: "BetterNowPlayingHost", targets: ["Bridge"]),
        .executable(name: "CoreChecks", targets: ["CoreChecks"])
    ],
    targets: [
        .target(name: "Shared"),
        .executableTarget(name: "Controller", dependencies: ["Shared"]),
        .executableTarget(name: "Bridge", dependencies: ["Shared"]),
        .executableTarget(name: "CoreChecks", dependencies: ["Shared"], path: "Tests/SharedTests")
    ]
)
