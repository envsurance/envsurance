// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/KeySlotError.swift (envsurance)

/// Why a passkey's slot could not be read, opened, saved or removed. Paths are kept for the app's own message and
/// are never written to a log.
public enum KeySlotError: Error, Sendable, Hashable {
    /// The file is not a slot Envsurance can read: not its JSON, or a field of the wrong size.
    case unreadable
    /// The slot comes from a later version of Envsurance, which it leaves as it is. Holds that version.
    case laterVersion(Int)
    /// The passkey's secret does not open this slot: another passkey's, or the slot was changed.
    case wrongPasskey
    /// The slot opened, but what it held is not a post-quantum key.
    case notAKey
    /// The slot could not be written. Holds what the system said.
    case notSaved(String)
    /// The slot could not be removed. Holds what the system said.
    case notRemoved(String)
}
