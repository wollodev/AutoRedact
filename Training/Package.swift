// swift-tools-version: 5.9
import PackageDescription

// Trains Caviardo's own name model. Kept apart from the main package because training needs
// Create ML, which only exists on macOS.
let package = Package(
    name: "CaviardoTraining",
    platforms: [.macOS("26.0")],
    dependencies: [.package(name: "Caviardo", path: "..")],
    targets: [
        .executableTarget(name: "train-model", dependencies: [.product(name: "CaviardoCore", package: "Caviardo")]),
    ]
)
