import Foundation
import MeltCore

/// Settings. The config file is the source of truth: changes in the UI are written to it, and the file is re-read when it changes.
@MainActor
final class Preferences: ObservableObject {
    @Published var intervalMinutes: Int {
        didSet { if oldValue != intervalMinutes { save() } }
    }

    @Published var language: AppLanguage {
        didSet {
            guard oldValue != language else { return }
            language.apply()
            save()
        }
    }

    /// Set when the config file couldn't be written, so the UI can say the change won't persist.
    @Published private(set) var saveError: String?

    /// The language at launch. Language changes take effect after a restart.
    let languageAtLaunch: AppLanguage

    private let file: ConfigFile
    private var watcher: ConfigWatcher?
    private var isReloading = false

    init(file: ConfigFile) {
        self.file = file
        let config = file.load()
        intervalMinutes = config.refreshIntervalMinutes
        let language = AppLanguage(rawValue: config.language) ?? .system
        self.language = language
        languageAtLaunch = language
        // Apply the language before any string is looked up, so it takes effect for this launch.
        language.apply()
        if !file.exists { save() }

        let watcher = ConfigWatcher(url: file.url) { [weak self] in
            Task { @MainActor in self?.reload() }
        }
        watcher.start()
        self.watcher = watcher
    }

    private var config: MeltConfig {
        MeltConfig(refreshIntervalMinutes: intervalMinutes, language: language.rawValue)
    }

    private func reload() {
        let config = file.load()
        // The file now holds the settings, so a previous save failure no longer applies.
        saveError = nil
        isReloading = true
        defer { isReloading = false }
        intervalMinutes = config.refreshIntervalMinutes
        language = AppLanguage(rawValue: config.language) ?? .system
    }

    private func save() {
        guard !isReloading else { return }
        do {
            try file.save(config)
            saveError = nil
        } catch {
            saveError = L("settings.saveFailed", (file.url.path as NSString).abbreviatingWithTildeInPath)
        }
    }
}
