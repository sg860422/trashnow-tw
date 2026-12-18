// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "TrashNowCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "TrashNowCore", targets: ["TrashNowCore"])
    ],
    targets: [
        .target(
            name: "TrashNowCore",
            path: "Shared"
        ),
        .testTarget(
            name: "TrashNowCoreTests",
            dependencies: ["TrashNowCore"],
            path: "Tests/TrashNowCoreTests"
        )
    ]
)
