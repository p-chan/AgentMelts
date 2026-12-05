import AppKit
import ServiceManagement

/// Launch at login, backed by the system's login items (SMAppService).
/// It's per-Mac system state, so it isn't stored in the config file shared through dotfiles.
@MainActor
final class LaunchAtLogin: ObservableObject {
    @Published private(set) var status = SMAppService.mainApp.status
    @Published private(set) var errorMessage: String?

    var isEnabled: Bool {
        status == .enabled || status == .requiresApproval
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        status = SMAppService.mainApp.status
    }

    /// The user can change it in System Settings at any time, so re-read it when shown.
    /// A previous error no longer applies once the state may have changed elsewhere.
    func refresh() {
        status = SMAppService.mainApp.status
        errorMessage = nil
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
