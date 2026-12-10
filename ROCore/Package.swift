// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ROCore",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "ROCore", targets: ["ROCore"]),
    ],
    targets: [
        .target(name: "ROCore", resources: [.process("Resources")]),
        .testTarget(name: "ROCoreTests", dependencies: ["ROCore"]),
    ]
)
