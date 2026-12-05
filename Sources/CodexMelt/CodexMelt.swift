import MeltApp
import MeltCore

@main
enum CodexMelt {
    @MainActor static func main() {
        MeltApplication.run(provider: CodexProvider(), configDirectory: "codexmelt")
    }
}
