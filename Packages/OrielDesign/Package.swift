// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "OrielDesign",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "OrielDesign", targets: ["OrielDesign"])
    ],
    targets: [
        // Add BodoniModa-Regular.ttf and SchibstedGrotesk-*.ttf under Sources/OrielDesign/Fonts
        // (both are SIL Open Font License, from Google Fonts) and register them with
        // OrielFonts.register() at launch.
        .target(name: "OrielDesign", resources: [.process("Fonts")])
    ]
)
