// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/PlannedFile.swift (envsurance)

/// A file the selection saves, with where it sits in the plan.
public struct PlannedFile: Sendable, Hashable {
    /// The file.
    public let file: FoundFile
    /// The watched folder it is in.
    public let folderID: PickedFolder.ID
    /// The path of the project it belongs to inside the watched folder, the nearest folder above it that holds
    /// a repository, or nil when no such folder is between it and the watched folder.
    public let project: [String]?
    /// Whether the user left it out, or a folder above it.
    public let isLeftOut: Bool
}
