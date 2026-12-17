// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/AgeKey.swift (envsurance)

/// A new post-quantum key pair. It lives in memory only while setup shows the key: the app saves the public
/// half and lets the key go. Its description leaves the key out, so it never reaches a log.
public struct AgeKey: Sendable, CustomStringConvertible {
    /// The key, `AGE-SECRET-KEY-PQ-1…`: the only thing that opens a snapshot.
    public let identity: String
    /// Its public half, `age1pq1…`, which snapshots are encrypted to.
    public let recipient: String

    /// A key pair as age-keygen wrote it.
    public init(identity: String, recipient: String) {
        self.identity = identity
        self.recipient = recipient
    }

    public var description: String {
        "AgeKey(recipient: \(recipient.prefix(16))…)"
    }
}
