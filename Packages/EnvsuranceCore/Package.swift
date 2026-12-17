// swift-tools-version: 6.0
// Packages/EnvsuranceCore/Package.swift (envsurance)
// The app's logic: which files are saved, and the scan that finds them. No UI framework, so it builds
// and tests with `swift test` alone. scripts/gate.sh runs its tests with warnings as errors.
import PackageDescription

let package = Package(
    name: "EnvsuranceCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "EnvsuranceCore", targets: ["EnvsuranceCore"])
    ],
    targets: [
        .target(name: "EnvsuranceCore"),
        .testTarget(
            name: "EnvsuranceCoreTests",
            dependencies: ["EnvsuranceCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
