// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/FoundFile.swift (envsurance)
import Foundation

/// A file the rules selected.
public struct FoundFile: Sendable, Hashable {
    /// The watched folder it was found in.
    public let root: URL
    /// Its path inside that folder, one name per item, as written on disk.
    public let components: [String]
    /// Where it is.
    public let url: URL
    /// Its size in bytes.
    public let size: Int
}
