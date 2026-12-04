// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "OrielIntelligence",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "OrielIntelligence", targets: ["OrielIntelligence"])
    ],
    dependencies: [
        .package(path: "../OrielModel")
    ],
    targets: [
        .target(name: "OrielIntelligence", dependencies: ["OrielModel"]),
        .testTarget(
            name: "OrielIntelligenceTests",
            dependencies: ["OrielIntelligence", "OrielModel"],
            resources: [.copy("Resources/evaluation-set.json")]
        )
    ]
)
