// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "ClipShelf",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "ClipShelfCore", targets: ["ClipShelfCore"]),
        .executable(name: "clipshelf-cli", targets: ["clipshelf-cli"])
    ],
    targets: [
        .target(
            name: "ClipShelfCore",
            dependencies: []
        ),
        .executableTarget(
            name: "clipshelf-cli",
            dependencies: ["ClipShelfCore"]
        ),
        .testTarget(
            name: "ClipShelfCoreTests",
            dependencies: ["ClipShelfCore"]
        )
    ]
)
