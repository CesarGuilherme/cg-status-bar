// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CGStatusBar",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "CGStatusBar",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "CGStatusBarTests",
            dependencies: ["CGStatusBar"],
            resources: [.process("fixtures")]
        ),
    ]
)
