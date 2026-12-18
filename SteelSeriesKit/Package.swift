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
            resources: [.copy("Resources/rivalcfg-devices.json"), .copy("Resources/tested-models.json")],
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "sshf",
            dependencies: ["SteelSeriesKit"]
        ),
        .testTarget(
            name: "SteelSeriesKitTests",
            dependencies: ["SteelSeriesKit"],
            resources: [.copy("Resources/rivalcfg-tests.json")]
        ),
    ]
)
