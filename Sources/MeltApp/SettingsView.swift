import AppKit
import MeltCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @StateObject private var launchAtLogin = LaunchAtLogin()

    var body: some View {
        Form {
            Section {
                Toggle(L("settings.launchAtLogin"), isOn: Binding(
                    get: { launchAtLogin.isEnabled },
                    set: { launchAtLogin.setEnabled($0) }
                ))
            } footer: {
                if let message = launchAtLogin.errorMessage {
                    Text(message).foregroundStyle(.red)
                } else if launchAtLogin.status == .requiresApproval {
                    HStack {
                        Text(L("settings.launchAtLogin.approval")).foregroundStyle(.secondary)
                        Spacer()
                        Button(L("settings.launchAtLogin.open")) { launchAtLogin.openSystemSettings() }
                    }
                }
            }

            Section {
                Picker(L("settings.language"), selection: $preferences.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
            } footer: {
                if preferences.language != preferences.languageAtLaunch {
                    HStack {
                        Text(L("settings.restartNote", AppInfo.name)).foregroundStyle(.secondary)
                        Spacer()
                        Button(L("settings.restart")) { AppLanguage.relaunch() }
                    }
                }
            }

            Section {
                Picker(L("settings.interval"), selection: $preferences.intervalMinutes) {
                    ForEach(MeltConfig.allowedIntervals, id: \.self) { minutes in
                        Text(Self.minutesText(minutes)).tag(minutes)
                    }
                }
            } footer: {
                if let saveError = preferences.saveError {
                    Text(saveError).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            launchAtLogin.refresh()
        }
        .frame(width: 360)
        .fixedSize()
    }

    /// Text like "2 min", formatted by the system for the current language.
    private static func minutesText(_ minutes: Int) -> String {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar.current
        calendar.locale = AppLanguage.locale
        formatter.calendar = calendar
        formatter.allowedUnits = [.minute]
        formatter.unitsStyle = .short
        return formatter.string(from: TimeInterval(minutes * 60)) ?? "\(minutes)"
    }
}

/// The Settings window. Minimize and zoom are shown disabled, as is standard.
@MainActor
final class SettingsWindowController {
    private let preferences: Preferences
    private var window: NSWindow?

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(preferences: preferences))
            // Size the window to its content (otherwise scroll bars appear).
            host.sizingOptions = .preferredContentSize
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable]
            window.title = L("settings.title", AppInfo.name)
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
