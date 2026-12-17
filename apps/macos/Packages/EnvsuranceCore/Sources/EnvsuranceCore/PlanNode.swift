// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/PlanNode.swift (envsurance)

/// One row of the tree under Leave out: a watched folder, a project, a folder or a file.
public struct PlanNode: Sendable, Hashable, Identifiable {
    /// What the row stands for.
    public enum Kind: Sendable, Hashable {
        case watchedFolder
        case project
        case folder
        case file
    }

    /// How the row's checkbox looks.
    public enum State: Sendable, Hashable {
        /// Everything in it is backed up.
        case included
        /// Some of what it holds is left out.
        case mixed
        /// It is left out, with everything in it.
        case leftOut
    }

    public let id: String
    /// The watched folder it is in.
    public let folderID: PickedFolder.ID
    /// Its path inside the watched folder. Empty for the watched folder.
    public let path: [String]
    /// The name the row shows.
    public let name: String
    public let kind: Kind
    /// What it holds, folders first, each group in Finder's order.
    public let children: [PlanNode]
    /// How many files are in it, left out or not. One for a file.
    public let files: Int
    /// How many of those are left out.
    public let leftOutFiles: Int
    /// Whether the user left out this item itself.
    public let isLeftOutItself: Bool
    /// Whether a folder above it is left out, so its checkbox cannot change on its own.
    public let isLockedByParent: Bool

    /// What a list that shows a tree asks for: the children, or nil for a row with nothing inside.
    public var outlineChildren: [PlanNode]? {
        children.isEmpty ? nil : children
    }

    /// The checkbox.
    public var state: State {
        if isLeftOutItself || isLockedByParent || (files > 0 && leftOutFiles == files) {
            return .leftOut
        }
        return leftOutFiles == 0 ? .included : .mixed
    }
}
