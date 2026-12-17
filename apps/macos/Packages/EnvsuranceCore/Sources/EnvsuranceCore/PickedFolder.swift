// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/PickedFolder.swift (envsurance)
import Foundation

/// A folder the user picked in the system's open panel: a watched folder, or the folder snapshots go into.
/// The sandbox lets the app back in only through the security-scoped bookmark the app made when it was picked.
public struct PickedFolder: Codable, Sendable, Hashable, Identifiable {
    /// Stays the same for the life of the folder in the settings, so what the user left out keeps pointing at it.
    public let id: UUID
    /// Where the folder was when the app last reached it, for display only. The bookmark is what finds it.
    public var path: String
    /// The security-scoped bookmark.
    public var bookmark: Data

    /// A folder with a new id.
    public init(id: UUID = UUID(), path: String, bookmark: Data) {
        self.id = id
        self.path = path
        self.bookmark = bookmark
    }

    /// The folder's own name, the last part of its path.
    public var name: String {
        URL(filePath: path, directoryHint: .isDirectory).lastPathComponent
    }
}
