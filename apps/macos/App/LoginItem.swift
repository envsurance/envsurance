// apps/macos/App/LoginItem.swift (envsurance)
import EnvsuranceCore
import Foundation
import Observation
import OSLog
import ServiceManagement

/// Whether Envsurance opens when the user logs in. macOS keeps that list, under System Settings, General, then Login
/// Items, and the user can change it there at any time. So the app keeps no answer of its own: it reads macOS's again
/// whenever the app comes to the front and whenever the switch for it shows.
@Observable
final class LoginItem {
    /// What macOS said when it was last asked.
    private(set) var state: LoginItemAdvice.State
    /// What the user does next, when macOS waits for them or didn't do what they asked.
    private(set) var advice: LoginItemAdvice?

    private let logger = Logger(subsystem: "com.envsurance.app", category: "login")

    init() {
        let found = LoginItem.read()
        state = found
        advice = LoginItemAdvice.standing(for: found)
    }

    /// Asks macOS again. What it said of the user's last change stays until something has changed.
    func refresh() {
        let found = LoginItem.read()
        guard found != state else {
            return
        }
        state = found
        advice = LoginItemAdvice.standing(for: found)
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
        state = LoginItem.read()
        advice = LoginItemAdvice.after(asking: on, state: state, refusal: refusal)
    }

    /// Opens System Settings at Login Items, where the user allows or removes the entry themselves.
    static func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// What macOS says of this copy of the app. It answers "not found" for an app that was never in its list.
    private static func read() -> LoginItemAdvice.State {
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
