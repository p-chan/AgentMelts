// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AgentMelts",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "ClaudeMelt", targets: ["ClaudeMelt"]),
        .executable(name: "CodexMelt", targets: ["CodexMelt"]),
        .executable(name: "melt-check", targets: ["melt-check"]),
    ],
    targets: [
        // Fetching and config. Depends only on Foundation.
        .target(name: "MeltCore", resources: [.process("Resources")]),
        // Menu bar and Settings UI, shared by the apps.
        .target(
            name: "MeltApp",
            dependencies: ["MeltCore"],
            // Copy lobe-icons as a folder so its LICENSE stays next to the icons.
            resources: [.process("Resources"), .copy("lobe-icons")]
        ),
        .executableTarget(name: "ClaudeMelt", dependencies: ["MeltApp", "MeltCore"]),
        .executableTarget(name: "CodexMelt", dependencies: ["MeltApp", "MeltCore"]),
        .executableTarget(name: "melt-check", dependencies: ["MeltCore"]),
        .testTarget(name: "MeltCoreTests", dependencies: ["MeltCore"]),
    ],
    swiftLanguageModes: [.v5]
)
