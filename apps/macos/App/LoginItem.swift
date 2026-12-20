// apps/macos/App/LoginItem.swift (envsurance)
import ServiceManagement

/// Whether Envsurance opens when the user logs in, through macOS's own list under System Settings, General,
/// then Login Items.
enum LoginItem {
    static var isOn: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Whether macOS waits for the user to allow it in System Settings.
    static var needsApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    /// Turns opening at login on or off. Turning it off when macOS has no login item for this copy does nothing:
    /// macOS answers that with "Operation not permitted". Turning it on can fail the same way when the user switched
    /// Envsurance off in Login Items, or when an earlier build of the same app holds the item, which happens to
    /// builds signed ad hoc, as the gate signs: then the item is switched in System Settings.
    static func set(_ on: Bool) throws {
        let service = SMAppService.mainApp
        if on {
            try service.register()
        } else if service.status != .notRegistered, service.status != .notFound {
            try service.unregister()
        }
    }

    /// Opens System Settings at Login Items, where the user allows or switches the item themselves.
    static func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
