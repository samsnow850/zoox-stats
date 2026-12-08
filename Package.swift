// swift-tools-version: 6.0
// Builds the app's pure-Swift core (zoox stats/Core) on its own, so its tests run with `swift test`.
import PackageDescription

let package = Package(
    name: "ZooxCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        .target(name: "ZooxCore", path: "zoox stats/Core"),
        .testTarget(name: "ZooxCoreTests", dependencies: ["ZooxCore"], path: "Tests/ZooxCoreTests"),
    ],
    swiftLanguageModes: [.v5]
)
