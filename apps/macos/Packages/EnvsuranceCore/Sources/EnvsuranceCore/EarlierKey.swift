// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/EarlierKey.swift (envsurance)
import Foundation

/// A key this Mac's snapshots were encrypted to until the user reset it. They still open with that key and with no
/// other, so the app remembers what it was called and until when it was in use. Nothing here opens or encrypts.
public struct EarlierKey: Codable, Sendable, Hashable {
    /// The name the key goes by in passkey apps and on its policy (`KeySlot.suggestedName`).
    public var name: String
    /// When the first snapshot with the next key was saved, in whole seconds, as a snapshot's name keeps it.
    public var until: Date

    /// A key called `name`, in use until `until`.
    public init(name: String, until: Date) {
        self.name = name
        self.until = until
    }
}
