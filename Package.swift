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
        // Shared fetching infrastructure and config. Depends only on Foundation.
        .target(name: "MeltCore", resources: [.process("Resources")]),
        // Menu bar and Settings UI, shared by the apps.
        .target(name: "MeltApp", dependencies: ["MeltCore"], resources: [.process("Resources")]),

        // Per-service fetching.
        .target(name: "ClaudeUsage", dependencies: ["MeltCore"], resources: [.process("Resources")]),
        .target(name: "CodexUsage", dependencies: ["MeltCore"], resources: [.process("Resources")]),

        // The apps. lobe-icons is copied as a folder so its LICENSE stays next to the icon.
        .executableTarget(name: "ClaudeMelt", dependencies: ["MeltApp", "ClaudeUsage"], resources: [.copy("lobe-icons")]),
        .executableTarget(name: "CodexMelt", dependencies: ["MeltApp", "CodexUsage"], resources: [.copy("lobe-icons")]),
        .executableTarget(name: "melt-check", dependencies: ["MeltCore", "ClaudeUsage", "CodexUsage"]),

        .testTarget(name: "MeltCoreTests", dependencies: ["MeltCore"]),
        .testTarget(name: "ClaudeUsageTests", dependencies: ["ClaudeUsage", "MeltCore"]),
        .testTarget(name: "CodexUsageTests", dependencies: ["CodexUsage", "MeltCore"]),
    ],
    swiftLanguageModes: [.v5]
)
