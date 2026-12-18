// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/WaitingGroup.swift (envsurance)

/// A project or folder Envsurance found for the first time. Its files stay out of every backup until the user
/// includes it or leaves it out.
public struct WaitingGroup: Sendable, Hashable, Identifiable {
    /// The group.
    public let group: FileGroup
    /// Its name, as the menu and the notification show it.
    public let name: String
    /// The keys of the files it would back up. They become known when the user includes it, so they are not
    /// announced again as new.
    public let fileKeys: [String]
    /// Those files' paths inside the watched folder. Kept in memory only, never in the settings: leaving out a
    /// group that is the watched folder itself leaves out these files, not the whole folder.
    public let filePaths: [[String]]

    /// A group found with these files.
    public init(group: FileGroup, name: String, fileKeys: [String], filePaths: [[String]]) {
        self.group = group
        self.name = name
        self.fileKeys = fileKeys
        self.filePaths = filePaths
    }

    /// What leaving this group out adds to the settings: the project or folder, or, for files right in the
    /// watched folder, each of those files, so the rest of the folder stays in.
    public var leftOut: [LeftOut] {
        guard group.path.isEmpty else {
            return [LeftOut(folderID: group.folderID, path: group.path)]
        }
        return filePaths.map { LeftOut(folderID: group.folderID, path: $0) }
    }

    /// How many files it would back up.
    public var files: Int {
        fileKeys.count
    }

    /// The group's key, unique among the groups found.
    public var id: String {
        group.key
    }
}
