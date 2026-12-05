import MeltApp
import MeltCore

@main
enum ClaudeMelt {
    @MainActor static func main() {
        MeltApplication.run(provider: ClaudeProvider(), configDirectory: "claudemelt")
    }
}
