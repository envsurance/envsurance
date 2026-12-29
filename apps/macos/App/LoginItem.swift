// apps/macos/App/LoginItem.swift (envsurance)
import AppKit
import EnvsuranceCore
import Observation
import OSLog
import ServiceManagement

/// Whether Envsurance opens when the user logs in. macOS keeps that list, under System Settings, General, then Login
/// Items, and the user can change it there at any time. So the app reads macOS's answer again whenever it comes to the
/// front and whenever the switch for it shows. The one thing it keeps is that the entry is another copy's, which macOS
/// tells only by refusing a change (`LoginItemReport`).
@Observable
final class LoginItem {
    /// What is known, and what the app shows for it.
    private(set) var report: LoginItemReport

    private let model: AppModel
    private let logger = Logger(subsystem: "com.envsurance.app", category: "login")

    /// Whether Envsurance opens at login, as macOS says now and `model` kept.
    init(model: AppModel) {
        self.model = model
        report = LoginItemReport(
            answer: LoginItem.read(),
            isHeld: model.settings.loginItemIsHeld,
            isRelease: ReleaseSignature.isPresent
        )
    }

    /// Asks macOS again. What it said of the user's last change stays until something has changed.
    func refresh() {
        take { $0.hear(LoginItem.read()) }
    }

    /// Looks whether macOS opened the app just now because the user logged in. Only the end of the launch knows: the
    /// event that opened the app is gone after that.
    func noteLaunch() {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let isLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if isLogin {
            logger.notice("macOS opened Envsurance at login")
            take { $0.openedAtLogin() }
        }
    }

    /// Asks macOS to open Envsurance at login, or to stop doing so.
    func set(_ on: Bool) {
        let service = SMAppService.mainApp
        var refusal: LoginItemAdvice.Refusal?
        do {
            if on {
                try service.register()
            } else if service.status != .notRegistered, service.status != .notFound {
                // Without an entry there is nothing to take out, and macOS answers that with "not permitted".
                try service.unregister()
            }
        } catch {
            let failure = error as NSError
            logger.error(
                "The login item did not change: \(failure.domain, privacy: .public) \(failure.code, privacy: .public)"
            )
            refusal = LoginItemAdvice.Refusal(code: failure.code, words: failure.localizedDescription)
        }
        take { $0.asked(for: on, now: LoginItem.read(), refusal: refusal) }
    }

    /// Opens System Settings at Login Items, where the user allows, adds or removes the entry themselves.
    static func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// Changes the report, and keeps whether the entry is another copy's for the next launch.
    private func take(_ change: (inout LoginItemReport) -> Void) {
        var next = report
        change(&next)
        if next != report {
            report = next
        }
        if model.settings.loginItemIsHeld != next.isHeld {
            model.update { $0.loginItemIsHeld = next.isHeld }
        }
    }

    /// What macOS says of this copy of the app. It answers "not found" for an app that was never in its list, and the
    /// same when the entry there is another copy's.
    private static func read() -> LoginItemReport.Answer {
        switch SMAppService.mainApp.status {
        case .enabled:
            return .on
        case .requiresApproval:
            return .waits
        default:
            return .off
        }
    }
}
