// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ShareSound",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "AudioBus"),
        .executableTarget(name: "ShareSound", dependencies: ["AudioBus"]),
        .testTarget(name: "ShareSoundTests", dependencies: ["ShareSound"])
    ]
)
