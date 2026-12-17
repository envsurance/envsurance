// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/TarEntry.swift (envsurance)
import Foundation

/// One file in a snapshot's archive.
public struct TarEntry: Sendable, Hashable {
    /// Its name in the archive: the path relative to the home folder, or `_outside_home/` and the full path.
    public let name: String
    /// Its permission bits, such as `0o600`.
    public let mode: Int
    /// When it last changed.
    public let modified: Date
    /// What it holds.
    public let contents: Data

    /// An entry for one file.
    public init(name: String, mode: Int, modified: Date, contents: Data) {
        self.name = name
        self.mode = mode
        self.modified = modified
        self.contents = contents
    }
}
