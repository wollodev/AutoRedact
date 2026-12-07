// swift-tools-version: 5.9
import PackageDescription

// Trains AutoRedact's own name model. Kept apart from the main package because training needs
// Create ML, which only exists on macOS.
let package = Package(
    name: "AutoRedactTraining",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "AutoRedact", path: "..")],
    targets: [
        .executableTarget(name: "train-name-model", dependencies: [.product(name: "AutoRedactCore", package: "AutoRedact")]),
    ]
)
