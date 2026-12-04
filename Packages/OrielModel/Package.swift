// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "OrielModel",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "OrielModel", targets: ["OrielModel"])
    ],
    targets: [
        .target(name: "OrielModel"),
        .testTarget(name: "OrielModelTests", dependencies: ["OrielModel"])
    ]
)
