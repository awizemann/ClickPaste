// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClickPasteCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ClickPasteCore", targets: ["ClickPasteCore"]),
    ],
    targets: [
        .target(name: "ClickPasteCore"),
        .testTarget(name: "ClickPasteCoreTests", dependencies: ["ClickPasteCore"]),
    ],
    swiftLanguageModes: [.v6]
)
