// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Stash/StashedCopy.swift (envsurance)

/// How the settings remember a stashed copy: by the SHA-256 of its place, so they hold no path, and with the
/// permissions of the file it was made of, which the file gets back if the copy is put back.
public struct StashedCopy: Codable, Sendable, Hashable {
    /// The SHA-256 of the copy's place.
    public var place: String
    /// The permissions of the file, as in `0o644`. The copy itself is readable by the user alone.
    public var mode: Int

    /// A copy at the place with this key, of a file with these permissions.
    public init(place: String, mode: Int) {
        self.place = place
        self.mode = mode
    }
}
