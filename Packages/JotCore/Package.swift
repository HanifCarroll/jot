// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JotCore",
    platforms: [
        .macOS(.v15),
        .iOS(.v18),
        .watchOS(.v11)
    ],
    products: [
        .library(
            name: "JotCore",
            targets: ["JotCore"]
        )
    ],
    targets: [
        .target(
            name: "JotCore"
        ),
        .testTarget(
            name: "JotCoreTests",
            dependencies: ["JotCore"]
        )
    ]
)
