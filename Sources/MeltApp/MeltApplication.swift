import AppKit
import Combine
import MeltCore

/// The shared entry point of ClaudeMelt and CodexMelt. Apps differ only in provider and config location.
public enum MeltApplication {
    @MainActor private static var delegate: AppDelegate?

    /// configDirectory: the folder name under ~/.config (e.g. claudemelt).
    @MainActor public static func run(provider: any UsageProvider, configDirectory: String) -> Never {
        let app = NSApplication.shared
        let delegate = AppDelegate(provider: provider, configDirectory: configDirectory)
        Self.delegate = delegate
        app.delegate = delegate
        // Stay out of the Dock (the .app also sets LSUIElement in Info.plist).
        app.setActivationPolicy(.accessory)
        app.run()
        exit(0)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let provider: any UsageProvider
    private let configDirectory: String
    private var preferences: Preferences!
    private var store: UsageStore!
    private var settings: SettingsWindowController!
    private var statusItem: StatusItemController!

    init(provider: any UsageProvider, configDirectory: String) {
        self.provider = provider
        self.configDirectory = configDirectory
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Load settings before any string lookup, to set the language.
        preferences = Preferences(file: ConfigFile(url: ConfigFile.defaultURL(directory: configDirectory)))
        store = UsageStore(provider: provider, preferences: preferences)
        settings = SettingsWindowController(preferences: preferences)
        statusItem = StatusItemController(store: store, settings: settings)
    }
}
