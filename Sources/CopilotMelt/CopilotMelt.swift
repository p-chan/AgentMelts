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
            // GitHub Copilot's purple.
            tint: Color(red: 133 / 255, green: 52 / 255, blue: 243 / 255),
            logo: (Bundle.appResources(target: "CopilotMelt") ?? .module).url(forResource: "copilot-logo", withExtension: "pdf", subdirectory: "lobe-icons")
                .flatMap(NSImage.init(contentsOf:)),
            configDirectory: "copilotmelt"
        ))
    }
}
