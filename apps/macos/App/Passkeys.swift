// apps/macos/App/Passkeys.swift (envsurance)
import AuthenticationServices
import CryptoKit
import EnvsuranceCore
import OSLog
import SwiftUI

/// Makes and uses the passkeys that open the user's key slots, through macOS's own passkey sheet. Every passkey
/// belongs to envsurance.com and is asked for the secret of the PRF extension for its slot's salt: that secret seals
/// and opens the slot, and the app lets it go as soon as it has. Nothing is sent anywhere: a sign-in needs a
/// challenge, and since no server checks it, the challenge is random.
enum Passkeys {
    /// A passkey just made, with the secret a sign-in with it gave for its slot's salt.
    struct Made {
        let credentialID: Data
        let authenticator: KeySlot.Authenticator
        let secret: SymmetricKey
    }

    /// The slot a passkey was used for, and the secret the passkey gave for that slot's salt.
    struct Used {
        let slot: KeySlot
        let secret: SymmetricKey
    }

    /// A passkey a sign-in may use, with the salt its secret is asked for.
    private struct Allowed {
        let credentialID: Data
        let authenticator: KeySlot.Authenticator
        let salt: Data
    }

    private static let logger = Logger(subsystem: "com.envsurance.app", category: "passkeys")

    /// Makes a passkey named `name`, in iCloud Keychain or another passkey app, or on a security key from macOS
    /// 26.4, then signs in with it once for its secret for `salt`. Sealing with the secret of a sign-in, not of the
    /// passkey's making, is what proves that a later sign-in gives the same secret. An app or a security key that holds
    /// one of the passkeys in `excluded` makes no other: those are the ones added already for the same key.
    static func make(
        name: String,
        salt: Data,
        excluded: [Data],
        using controller: AuthorizationController
    ) async throws -> Made {
        guard PasskeySupport.isAvailable else {
            throw PasskeyError.unavailable
        }
        let userID = random(bytes: 16)
        let challenge = random(bytes: 32)
        let platform = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: KeySlot.domain)
            .createCredentialRegistrationRequest(challenge: challenge, name: name, userID: userID)
        platform.displayName = name
        platform.userVerificationPreference = .required
        platform.excludedCredentials = excluded.map {
            ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0)
        }
        platform.prf = .checkForSupport
        var requests: [ASAuthorizationRequest] = [platform]
        requests += securityKeyRegistration(name: name, userID: userID, challenge: challenge, excluded: excluded)
        let result = try await perform(requests, using: controller)
        let made: Allowed
        if case .passkeyRegistration(let credential) = result {
            guard credential.prf?.isSupported == true else {
                logger.notice("A new passkey offers no PRF secret")
                throw PasskeyError.noSecret
            }
            made = Allowed(credentialID: credential.credentialID, authenticator: .passkey, salt: salt)
        } else if case .securityKeyRegistration(let credential) = result {
            guard securityKeyOffersSecret(credential) else {
                logger.notice("A new security key offers no PRF secret")
                throw PasskeyError.noSecret
            }
            made = Allowed(credentialID: credential.credentialID, authenticator: .securityKey, salt: salt)
        } else {
            throw PasskeyError.failed(String(localized: "macOS answered with something other than a passkey."))
        }
        logger.notice("Made a passkey, signing in with it once for its secret")
        let (_, secret) = try await signIn(allowing: [made], using: controller)
        return Made(credentialID: made.credentialID, authenticator: made.authenticator, secret: secret)
    }

    /// Signs in with one of the passkeys that have a slot in `slots`, the one the user picks in macOS's sheet, and
    /// returns its slot with the secret it gave for the slot's salt.
    static func use(_ slots: [KeySlot], using controller: AuthorizationController) async throws -> Used {
        guard PasskeySupport.isAvailable else {
            throw PasskeyError.unavailable
        }
        let allowed = slots.map {
            Allowed(credentialID: $0.credentialID, authenticator: $0.authenticator, salt: $0.salt)
        }
        let (credentialID, secret) = try await signIn(allowing: allowed, using: controller)
        guard let slot = slots.first(where: { $0.credentialID == credentialID }) else {
            throw PasskeyError.noSlot
        }
        logger.notice("Signed in with a passkey that has a slot")
        return Used(slot: slot, secret: secret)
    }

    /// Bytes from the system's secure random generator, as a salt, a user id or a challenge.
    static func random(bytes count: Int) -> Data {
        SymmetricKey(size: SymmetricKeySize(bitCount: count * 8)).withUnsafeBytes { Data($0) }
    }

    // MARK: Signing in

    /// Signs in with one of `allowed`, and returns which one with the secret it gave for its salt. A security key is
    /// offered from macOS 26.4, the first to hand its secret to an app.
    private static func signIn(
        allowing allowed: [Allowed],
        using controller: AuthorizationController
    ) async throws -> (Data, SymmetricKey) {
        let challenge = random(bytes: 32)
        var requests: [ASAuthorizationRequest] = []
        let passkeys = allowed.filter { $0.authenticator == .passkey }
        if let input = prfInput(for: passkeys) {
            let request = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: KeySlot.domain)
                .createCredentialAssertionRequest(challenge: challenge)
            request.allowedCredentials = passkeys.map {
                ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0.credentialID)
            }
            request.userVerificationPreference = .required
            request.prf = input
            requests.append(request)
        }
        requests += securityKeyAssertion(allowed.filter { $0.authenticator == .securityKey }, challenge: challenge)
        guard !requests.isEmpty else {
            throw PasskeyError.noSlot
        }
        let result = try await perform(requests, using: controller)
        if case .passkeyAssertion(let credential) = result {
            guard let output = credential.prf else {
                throw PasskeyError.noSecret
            }
            return (credential.credentialID, output.first)
        }
        if case .securityKeyAssertion(let credential) = result, let secret = securityKeySecret(credential) {
            return (credential.credentialID, secret)
        }
        throw PasskeyError.noSecret
    }

    /// The PRF input for a sign-in with `allowed`: each passkey's own salt. The default salt is never used, since the
    /// sheet offers only the passkeys listed; it is the first one's, as the request needs one. Nil for no passkeys.
    private static func prfInput(for allowed: [Allowed]) -> ASAuthorizationPublicKeyCredentialPRFAssertionInput? {
        guard let first = allowed.first else {
            return nil
        }
        var byCredential: [Data: ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues] = [:]
        for item in allowed {
            byCredential[item.credentialID] = .init(saltInput1: item.salt, saltInput2: nil)
        }
        return .inputValues(.init(saltInput1: first.salt, saltInput2: nil), perCredentialInputValues: byCredential)
    }

    // MARK: Security keys, from macOS 26.4

    /// The request that makes a passkey on a security key, when macOS hands an app a security key's secret.
    private static func securityKeyRegistration(
        name: String,
        userID: Data,
        challenge: Data,
        excluded: [Data]
    ) -> [ASAuthorizationRequest] {
        #if compiler(>=6.3)
        if #available(macOS 26.4, *) {
            let provider = ASAuthorizationSecurityKeyPublicKeyCredentialProvider(relyingPartyIdentifier: KeySlot.domain)
            let request = provider.createCredentialRegistrationRequest(
                challenge: challenge,
                displayName: name,
                name: name,
                userID: userID
            )
            request.credentialParameters = [ASAuthorizationPublicKeyCredentialParameters(algorithm: .ES256)]
            request.userVerificationPreference = .required
            // The slot names the passkey, so the key need not keep it among the few it can list.
            request.residentKeyPreference = .discouraged
            request.excludedCredentials = excluded.map {
                ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor(
                    credentialID: $0,
                    transports: ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor.Transport.allSupported
                )
            }
            request.prf = .checkForSupport
            return [request]
        }
        #endif
        return []
    }

    /// The request that signs in with one of `allowed` on a security key, when there is any and macOS allows it.
    private static func securityKeyAssertion(_ allowed: [Allowed], challenge: Data) -> [ASAuthorizationRequest] {
        #if compiler(>=6.3)
        if #available(macOS 26.4, *), let input = prfInput(for: allowed) {
            let request = ASAuthorizationSecurityKeyPublicKeyCredentialProvider(relyingPartyIdentifier: KeySlot.domain)
                .createCredentialAssertionRequest(challenge: challenge)
            request.allowedCredentials = allowed.map {
                ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor(
                    credentialID: $0.credentialID,
                    transports: ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor.Transport.allSupported
                )
            }
            request.userVerificationPreference = .required
            request.prf = input
            return [request]
        }
        #endif
        return []
    }

    /// Whether a passkey just made on a security key can give a secret.
    private static func securityKeyOffersSecret(
        _ credential: ASAuthorizationSecurityKeyPublicKeyCredentialRegistration
    ) -> Bool {
        #if compiler(>=6.3)
        if #available(macOS 26.4, *) {
            return credential.prf?.isSupported == true
        }
        #endif
        return false
    }

    /// The secret a security key gave in a sign-in, or nil.
    private static func securityKeySecret(
        _ credential: ASAuthorizationSecurityKeyPublicKeyCredentialAssertion
    ) -> SymmetricKey? {
        #if compiler(>=6.3)
        if #available(macOS 26.4, *) {
            return credential.prf?.first
        }
        #endif
        return nil
    }

    // MARK: Asking macOS

    /// Shows macOS's passkey sheet for `requests`, and turns its errors into `PasskeyError`.
    private static func perform(
        _ requests: [ASAuthorizationRequest],
        using controller: AuthorizationController
    ) async throws -> ASAuthorizationResult {
        do {
            return try await controller.performRequests(requests)
        } catch {
            let failure = error as NSError
            logger.error(
                "A passkey request ended: \(failure.domain, privacy: .public) \(failure.code, privacy: .public)"
            )
            throw mapped(failure)
        }
    }

    private static func mapped(_ failure: NSError) -> PasskeyError {
        guard failure.domain == ASAuthorizationError.errorDomain else {
            return .failed(failure.localizedDescription)
        }
        switch failure.code {
        case ASAuthorizationError.Code.canceled.rawValue:
            return .canceled
        case 1006:
            // ASAuthorizationError.matchedExcludedCredential: the passkey app or the security key holds a passkey
            // that is added already for this key.
            return .alreadyAdded
        default:
            return .failed(failure.localizedFailureReason ?? failure.localizedDescription)
        }
    }
}
