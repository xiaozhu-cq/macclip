// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacClip",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "MacClip", targets: ["MacClip"]),
        .executable(name: "clipcli", targets: ["clipcli"]),
        .library(name: "ClipCore", targets: ["ClipCore"]),
    ],
    targets: [
        .target(name: "ClipCore"),
        .executableTarget(name: "MacClip", dependencies: ["ClipCore"]),
        .executableTarget(name: "clipcli", dependencies: ["ClipCore"]),
        .testTarget(name: "ClipCoreTests", dependencies: ["ClipCore"]),
    ],
    // Swift 5 language mode: the AppKit/Carbon bridging in this app is not worth
    // the strict-concurrency churn, and it keeps the UI code readable.
    swiftLanguageModes: [.v5]
)