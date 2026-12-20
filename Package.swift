// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "KillerGorilla",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "KillerGorillaCore",
            targets: ["KillerGorillaCore"]
        ),
        .executable(
            name: "KillerGorillaApp",
            targets: ["KillerGorillaApp"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.0.1"),
    ],
    targets: [
        .target(
            name: "KillerGorillaCore",
            path: "Sources/KillerGorillaCore"
        ),
        .executableTarget(
            name: "KillerGorillaApp",
            dependencies: [
                "KillerGorillaCore",
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCFrame", package: "BBCGameKit"),
            ],
            path: "Sources/KillerGorillaApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics")
            ]
        ),
        .testTarget(
            name: "KillerGorillaCoreTests",
            dependencies: ["KillerGorillaCore"],
            path: "Tests/KillerGorillaCoreTests"
        )
    ]
)
