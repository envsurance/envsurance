// apps/macos/App/PasskeySupport.swift (envsurance)
import EnvsuranceCore
import Security

/// Whether this copy of Envsurance can use passkeys. A passkey belongs to envsurance.com, and macOS lets an app use
/// one only when the app is signed with that link (the associated domains entitlement, which a provisioning profile
/// authorizes): the released app and the test copies are, the gate's ad hoc build is not.
enum PasskeySupport {
    /// The entitlement that links the app to its domains.
    static let entitlement = "com.apple.developer.associated-domains"

    /// Whether this copy is signed with its link to envsurance.com for passkeys.
    static var isAvailable: Bool {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, entitlement as CFString, nil),
              let domains = value as? [String]
        else {
            return false
        }
        // The test copies carry the domain with ?mode=developer, which reads the association file from the site itself.
        let link = "webcredentials:\(KeySlot.domain)"
        return domains.contains { $0 == link || $0.hasPrefix(link + "?") }
    }

    /// Whether macOS hands an app the secret of a security key, which it does from macOS 26.4. Passkeys in iCloud
    /// Keychain give theirs from macOS 15, Envsurance's oldest macOS.
    static var securityKeys: Bool {
        #if compiler(>=6.3)
        if #available(macOS 26.4, *) {
            return true
        }
        #endif
        return false
    }
}
