// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Caviardo",
    defaultLocalization: "en",
    // macOS 26 and iOS 26: the first systems with the on-device language model and the current design.
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: [
        .library(name: "CaviardoCore", targets: ["CaviardoCore"]),
    ],
    targets: [
        // Shared logic: loading, OCR, detection, export. The app itself lives in Caviardo.xcodeproj.
        .target(name: "CaviardoCore", resources: [.copy("Resources/CaviardoModel.mlmodelc")]),
        // Command-line front end for scripting and batch use.
        .executableTarget(name: "caviardo-cli", dependencies: ["CaviardoCore"]),
        // Local MCP server, so AI assistants can redact a document before reading it.
        .executableTarget(name: "caviardo-mcp", dependencies: ["CaviardoCore"]),
        // The labelled sample documents in Corpus/ measure how well the detector works.
        .testTarget(name: "CaviardoCoreTests", dependencies: ["CaviardoCore"], resources: [.copy("Corpus")]),
    ]
)
