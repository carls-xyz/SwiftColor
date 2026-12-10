// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "SwiftColor",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "SwiftColor", path: "Sources/SwiftColor"),
        .testTarget(name: "SwiftColorTests", dependencies: ["SwiftColor"], path: "Tests/SwiftColorTests")
    ]
)
