import AppKit
import CopilotUsage
import MeltApp
import MeltCore
import SwiftUI

@main
enum CopilotMelt {
    @MainActor static func main() {
        MeltApplication.run(MeltAppConfiguration(
            provider: CopilotProvider(),
            // Black, the color Lobe Icons gives Copilot; white in dark mode so it stays visible.
            tint: .primary,
            logo: (Bundle.appResources(target: "CopilotMelt") ?? .module).url(forResource: "copilot-logo", withExtension: "pdf", subdirectory: "lobe-icons")
                .flatMap(NSImage.init(contentsOf:)),
            configDirectory: "copilotmelt"
        ))
    }
}
