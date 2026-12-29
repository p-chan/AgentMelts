import AppKit
import MeltCore
import SwiftUI

/// What makes each app (ClaudeMelt, CodexMelt, CopilotMelt) different. Everything else is shared.
public struct MeltAppConfiguration {
    public var provider: any UsageProvider
    /// The bar color in the menu.
    public var tint: Color
    /// The menu bar logo. It's drawn as a template image, so its colors are ignored.
    public var logo: NSImage?
    /// The folder name under ~/.config (e.g. claudemelt).
    public var configDirectory: String

    public init(provider: any UsageProvider, tint: Color, logo: NSImage?, configDirectory: String) {
        self.provider = provider
        self.tint = tint
        self.logo = logo
        self.configDirectory = configDirectory
    }
}

/// The shared entry point of the apps.
public enum MeltApplication {
    @MainActor private static var delegate: AppDelegate?

    @MainActor public static func run(_ configuration: MeltAppConfiguration) -> Never {
        let app = NSApplication.shared
        let delegate = AppDelegate(configuration: configuration)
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
    private let configuration: MeltAppConfiguration
    private var preferences: Preferences!
    private var store: UsageStore!
    private var settings: SettingsWindowController!
    private var statusItem: StatusItemController!

    init(configuration: MeltAppConfiguration) {
        self.configuration = configuration
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Load settings before any string lookup, to set the language.
        let file = ConfigFile(url: ConfigFile.defaultURL(directory: configuration.configDirectory))
        preferences = Preferences(file: file)
        store = UsageStore(provider: configuration.provider, tint: configuration.tint, preferences: preferences)
        settings = SettingsWindowController(preferences: preferences)
        statusItem = StatusItemController(store: store, logo: configuration.logo, settings: settings)
    }
}
