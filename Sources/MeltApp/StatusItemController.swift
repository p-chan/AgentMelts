import AppKit
import Combine
import MeltCore
import SwiftUI

/// The menu bar item. The menu is a system NSMenu;
/// only the usage panel at the top is an embedded SwiftUI view.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let store: UsageStore
    private let settings: SettingsWindowController
    private let statusItem: NSStatusItem
    private let panelHost: NSHostingView<ProviderPanel>
    private let refreshItem: NSMenuItem
    private var cancellable: AnyCancellable?

    init(store: UsageStore, settings: SettingsWindowController) {
        self.store = store
        self.settings = settings
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        panelHost = NSHostingView(rootView: ProviderPanel(store: store))
        refreshItem = NSMenuItem(title: L("menu.refresh"), action: #selector(refreshNow), keyEquivalent: "r")
        super.init()

        let font = Self.monospacedDigitMenuBarFont()
        statusItem.button?.font = font
        statusItem.button?.image = Self.logo(for: store.id, font: font)
        statusItem.button?.imagePosition = .imageLeading
        statusItem.menu = makeMenu()
        updateTitle()

        // objectWillChange fires before the change, so update on the next run loop turn.
        cancellable = store.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.storeDidChange() }
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self

        let panelItem = NSMenuItem()
        panelItem.view = panelHost
        menu.addItem(panelItem)
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: L("menu.settings"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        refreshItem.target = self
        menu.addItem(refreshItem)
        menu.addItem(.separator())

        menu.addItem(NSMenuItem(title: L("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        return menu
    }

    private func storeDidChange() {
        updateTitle()
        updateRefreshItem()
        resizePanel()
    }

    private func updateTitle() {
        statusItem.button?.title = store.menuBarTitle
    }

    private func updateRefreshItem() {
        refreshItem.title = store.isFetching ? L("menu.refreshing") : L("menu.refresh")
        refreshItem.isEnabled = !store.isFetching
    }

    /// The height depends on the content (errors, etc.), so resize the view to fit.
    private func resizePanel() {
        panelHost.frame.size = panelHost.fittingSize
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateRefreshItem()
        resizePanel()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem === refreshItem ? !store.isFetching : true
    }

    @objc private func refreshNow() {
        Task { await store.refresh(manual: true) }
    }

    @objc private func openSettings() {
        settings.show()
    }

    /// The menu bar logo, as a template image so the system picks the color.
    private static func logo(for id: ProviderID, font: NSFont) -> NSImage? {
        let name = switch id {
        case .claude: "claude-logo"
        case .codex: "codex-logo"
        }
        guard let url = Bundle.module.url(forResource: name, withExtension: "pdf", subdirectory: "lobe-icons"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.isTemplate = true
        // Match the text height.
        let side = (font.ascender - font.descender).rounded()
        image.size = NSSize(width: side, height: side)
        image.accessibilityDescription = id.displayName
        return image
    }

    /// The standard menu bar font with monospaced digits.
    private static func monospacedDigitMenuBarFont() -> NSFont {
        let base = NSFont.menuBarFont(ofSize: 0)
        let descriptor = base.fontDescriptor.addingAttributes([
            .featureSettings: [[
                NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector,
            ]],
        ])
        return NSFont(descriptor: descriptor, size: 0) ?? base
    }
}
