// apps/macos/App/PasskeyError.swift (envsurance)

/// Why adding or using a passkey did not work.
nonisolated enum PasskeyError: Error, Equatable {
    /// The user closed macOS's passkey sheet. Nothing to tell them.
    case canceled
    /// This copy of Envsurance is not signed with its link to envsurance.com, which passkeys need: the gate's own
    /// build is signed ad hoc.
    case unavailable
    /// The passkey gave no secret to seal the key with: its passkey app does not offer the PRF extension.
    case noSecret
    /// The passkey app or the security key holds a passkey for this key already.
    case alreadyAdded
    /// macOS refused or failed, for instance when it could not confirm the link to envsurance.com. Holds what it said.
    case failed(String)
    /// The backup folder holds no slot for the passkey that was used.
    case noSlot
    /// The key typed in is not the one this Mac's backups use.
    case otherKey
}
