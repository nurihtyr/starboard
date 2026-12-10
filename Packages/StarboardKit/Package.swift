// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StarboardKit",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "StarboardKit", targets: ["StarboardKit"]),
        .library(name: "StarboardUI", targets: ["StarboardUI"]),
        .executable(name: "starboard-snapshots", targets: ["Snapshots"]),
    ],
    targets: [
        .target(name: "StarboardKit"),
        .target(name: "StarboardUI", dependencies: ["StarboardKit"]),
        .executableTarget(name: "Snapshots", dependencies: ["StarboardKit", "StarboardUI"]),
        .testTarget(name: "StarboardKitTests", dependencies: ["StarboardKit", "StarboardUI"]),
    ]
)
