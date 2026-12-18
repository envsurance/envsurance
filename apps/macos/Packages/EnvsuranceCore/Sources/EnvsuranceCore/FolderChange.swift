// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/FolderChange.swift (envsurance)

/// One change macOS reported inside a watched folder: a file, or a folder made, renamed or removed. A folder
/// change also stands for a change macOS could not name one file at a time.
public struct FolderChange: Sendable, Hashable {
    /// Where it happened, as macOS names the place: the real path, with links resolved.
    public let path: String
    /// Whether the place is a folder, or a change macOS reported for a whole folder.
    public let isFolder: Bool

    /// A change at `path`.
    public init(path: String, isFolder: Bool) {
        self.path = path
        self.isFolder = isFolder
    }
}
