// swift-tools-version: 5.9
import PackageDescription

// Trains AutoRedact's own name model. Kept apart from the main package because training needs
// Create ML, which only exists on macOS.
let package = Package(
    name: "AutoRedactTraining",
    platforms: [.macOS("26.0")],
    dependencies: [.package(name: "AutoRedact", path: "..")],
    targets: [
        .executableTarget(name: "train-model", dependencies: [.product(name: "AutoRedactCore", package: "AutoRedact")]),
    ]
)
