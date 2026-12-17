// swift-tools-version: 6.0
// apps/macos/Packages/EnvsuranceCore/Package.swift (envsurance)
// The app's logic: which files are saved, the scan that finds them, the settings, and the snapshot that
// packs, compresses and encrypts them. No UI framework, so it builds and tests with `swift test` alone.
// scripts/gate.sh runs its tests with warnings as errors, after scripts/build-age.sh has built the age
// helpers that the encryption tests run. The tests read the shared vectors from shared/file-rules.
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
            dependencies: ["EnvsuranceCore"]
        ),
    ]
)
