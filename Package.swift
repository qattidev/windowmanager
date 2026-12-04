// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "WindowManager",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "WindowManagerCore",
            targets: ["WindowManagerCore"]
        ),
        .executable(
            name: "WindowManagerApp",
            targets: ["WindowManagerApp"]
        )
    ],
    targets: [
        .target(
            name: "WindowManagerCore",
            path: "Sources/WindowManagerCore"
        ),
        .executableTarget(
            name: "WindowManagerApp",
            dependencies: ["WindowManagerCore"],
            path: "Sources/WindowManagerApp"
        ),
        .testTarget(
            name: "WindowManagerCoreTests",
            dependencies: ["WindowManagerCore"],
            path: "Tests/WindowManagerCoreTests"
        )
    ]
)
