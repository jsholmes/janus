// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Janus",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "JanusCore",
            targets: ["JanusCore"]
        ),
        .executable(
            name: "Janus",
            targets: ["Janus"]
        ),
    ],
    targets: [
        .target(
            name: "JanusCore",
            path: "Sources/JanusCore"
        ),
        .executableTarget(
            name: "Janus",
            dependencies: ["JanusCore"],
            path: "Sources/Janus"
        ),
        .testTarget(
            name: "JanusCoreTests",
            dependencies: ["JanusCore"],
            path: "Tests/JanusCoreTests"
        ),
    ]
)
