// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "OrielActions",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "OrielActions", targets: ["OrielActions"])
    ],
    dependencies: [
        .package(path: "../OrielModel"),
        .package(path: "../OrielIntelligence")
    ],
    targets: [
        .target(name: "OrielActions", dependencies: ["OrielModel", "OrielIntelligence"]),
        .testTarget(name: "OrielActionsTests", dependencies: ["OrielActions", "OrielModel", "OrielIntelligence"])
    ]
)
