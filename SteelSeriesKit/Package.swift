// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SteelSeriesKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "SteelSeriesKit", targets: ["SteelSeriesKit"]),
    ],
    targets: [
        .target(
            name: "SteelSeriesKit",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .testTarget(
            name: "SteelSeriesKitTests",
            dependencies: ["SteelSeriesKit"]
        ),
    ]
)
