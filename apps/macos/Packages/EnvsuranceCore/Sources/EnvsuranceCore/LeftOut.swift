// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/LeftOut.swift (envsurance)

/// A project, a folder or a file the user unticked: it and everything inside it stay out of every snapshot.
public struct LeftOut: Codable, Sendable, Hashable {
    /// The watched folder it is in.
    public var folderID: PickedFolder.ID
    /// Its path inside that folder, one name per item, as written on disk. Empty for the whole watched folder.
    public var path: [String]

    /// What is left out: this path in this watched folder.
    public init(folderID: PickedFolder.ID, path: [String]) {
        self.folderID = folderID
        self.path = path
    }

    /// Whether this covers `path` in `folderID`: the same item, or one inside it.
    public func covers(folderID: PickedFolder.ID, path other: [String]) -> Bool {
        self.folderID == folderID && other.count >= path.count && Array(other.prefix(path.count)) == path
    }

    /// The list after the user ticks or unticks an item: unticking leaves it out with all it holds; ticking
    /// takes it back in with all it holds. An item inside one that is left out cannot be ticked on its own.
    public static func toggled(
        _ list: [LeftOut],
        folderID: PickedFolder.ID,
        path: [String],
        include: Bool
    ) -> [LeftOut] {
        let item = LeftOut(folderID: folderID, path: path)
        var kept = list.filter { !item.covers(folderID: $0.folderID, path: $0.path) }
        if !include {
            kept.append(LeftOut(folderID: folderID, path: path))
        }
        return kept
    }

    /// Whether any entry of `list` covers `path` in `folderID`.
    public static func covers(_ list: [LeftOut], folderID: PickedFolder.ID, path: [String]) -> Bool {
        list.contains { $0.covers(folderID: folderID, path: path) }
    }
}
