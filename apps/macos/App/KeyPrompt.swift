// apps/macos/App/KeyPrompt.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import Observation
import OSLog
import SwiftUI

/// Where the user hands over their key, typed, pasted or through a passkey: what the field holds, what went wrong,
/// and the key either way gives. A restore and the history of files each hold one, and the key is let go as soon as
/// it has opened something.
@Observable
final class KeyPrompt {
    /// The key as the user typed or pasted it.
    var text = ""
    /// Why the key did not open anything, in words.
    var problem: LocalizedStringResource?
    /// The passkeys' slots in the backup folder that may open what the key is asked for. A slot of an earlier key opens
    /// the backups that key made.
    var slots: [KeySlot] = []

    private let logger = Logger(subsystem: "com.envsurance.app", category: "key")

    /// Whether a passkey can give the key: this copy of the app can use passkeys, and there is a slot for it.
    var offersPasskeys: Bool {
        PasskeySupport.isAvailable && !slots.isEmpty
    }

    /// Puts what the clipboard holds into the field.
    func paste() {
        text = Clipboard.text ?? ""
    }

    /// The key in the field, or nil, with the problem said, when the field holds none.
    func typedIdentity() -> String? {
        problem = nil
        guard let identity = AgeFormat.identity(from: text) else {
            problem = ErrorText.of(AgeFormat.holdsClassicIdentity(text) ? AgeError.classicKey : AgeError.invalidKey)
            return nil
        }
        return identity
    }

    /// The key a passkey gives: macOS's sheet offers the passkeys that have a slot here, and the one the user picks
    /// opens its slot. Nil when the user closed the sheet, or, with the problem said, when no slot opened.
    func passkeyIdentity(using controller: AuthorizationController) async -> String? {
        problem = nil
        do {
            let used = try await Passkeys.use(slots, using: controller)
            return try used.slot.open(with: used.secret)
        } catch PasskeyError.canceled {
            return nil
        } catch {
            logger.error("A passkey did not open its slot")
            problem = ErrorText.of(error)
            return nil
        }
    }

    /// Lets go of the key once it has opened something, from the field and from the clipboard.
    func accept(_ identity: String) {
        _ = Clipboard.clear(ifHolding: identity)
        clear()
    }

    /// Empties the field, with the problem.
    func clear() {
        text = ""
        problem = nil
    }
}
