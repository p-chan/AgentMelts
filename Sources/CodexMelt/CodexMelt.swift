import AppKit
import CodexUsage
import MeltApp
import MeltCore
import SwiftUI

@main
enum CodexMelt {
    @MainActor static func main() {
        MeltApplication.run(MeltAppConfiguration(
            provider: CodexProvider(),
            // White; black in light mode so it stays visible.
            tint: .primary,
            logo: (Bundle.appResources(target: "CodexMelt") ?? .module).url(forResource: "codex-logo", withExtension: "pdf", subdirectory: "lobe-icons")
                .flatMap(NSImage.init(contentsOf:)),
            configDirectory: "codexmelt"
        ))
    }
}
