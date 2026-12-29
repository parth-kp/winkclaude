// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "WinkClaude",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "WinkCore"),
        .executableTarget(name: "WinkHook", dependencies: ["WinkCore"]),
        .executableTarget(name: "WinkClaude", dependencies: ["WinkCore"]),
        .testTarget(name: "WinkCoreTests", dependencies: ["WinkCore"]),
        .testTarget(name: "WinkPictureTests", dependencies: ["WinkClaude"]),
    ],
    swiftLanguageModes: [.v5]
)
