import AppKit
import ClaudeUsage
import MeltApp
import MeltCore
import SwiftUI

@main
enum ClaudeMelt {
    @MainActor static func main() {
        MeltApplication.run(MeltAppConfiguration(
            provider: ClaudeProvider(),
            // Claude's brand color (the "claude" color in Claude Code's theme).
            tint: Color(red: 215 / 255, green: 119 / 255, blue: 87 / 255),
            logo: (Bundle.appResources(target: "ClaudeMelt") ?? .module).url(forResource: "claude-logo", withExtension: "pdf", subdirectory: "lobe-icons")
                .flatMap(NSImage.init(contentsOf:)),
            configDirectory: "claudemelt"
        ))
    }
}
