// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "SoundShare",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "AudioBus"),
        .executableTarget(name: "SoundShare", dependencies: ["AudioBus"]),
        .testTarget(name: "SoundShareTests", dependencies: ["SoundShare"])
    ]
)
