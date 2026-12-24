// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LockDockLock",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "DockGeometry"),
        .executableTarget(name: "LockDockLock", dependencies: ["DockGeometry"]),
        .testTarget(name: "DockGeometryTests", dependencies: ["DockGeometry"]),
    ]
)
