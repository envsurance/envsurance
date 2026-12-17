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

    static func set(_ on: Bool) throws {
        if on {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
