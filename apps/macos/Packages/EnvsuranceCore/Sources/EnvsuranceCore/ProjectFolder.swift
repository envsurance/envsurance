// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/ProjectFolder.swift (envsurance)
import Foundation

/// A folder that holds a Git repository: a project, as setup counts and shows them.
public struct ProjectFolder: Sendable, Hashable {
    /// The watched folder it was found in.
    public let root: URL
    /// Its path inside that folder, one name per item, as written on disk. Empty when the watched folder
    /// is a repository itself.
    public let components: [String]
    /// Where it is.
    public let url: URL
}
