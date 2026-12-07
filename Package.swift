// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AutoRedact",
    defaultLocalization: "en",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "AutoRedactCore", targets: ["AutoRedactCore"]),
    ],
    targets: [
        // Shared logic: loading, OCR, detection, export. The app itself lives in AutoRedact.xcodeproj.
        .target(name: "AutoRedactCore", resources: [.copy("Resources/AutoRedactNames.mlmodelc")]),
        // Command-line front end for scripting and batch use.
        .executableTarget(name: "autoredact-cli", dependencies: ["AutoRedactCore"]),
        // Local MCP server, so AI assistants can redact a document before reading it.
        .executableTarget(name: "autoredact-mcp", dependencies: ["AutoRedactCore"]),
        // The labelled sample documents in Corpus/ measure how well the detector works.
        .testTarget(name: "AutoRedactCoreTests", dependencies: ["AutoRedactCore"], resources: [.copy("Corpus")]),
    ]
)
