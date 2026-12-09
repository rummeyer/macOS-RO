// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ROCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "ROCore", targets: ["ROCore"]),
    ],
    targets: [
        .target(name: "ROCore"),
        .testTarget(name: "ROCoreTests", dependencies: ["ROCore"]),
    ]
)
