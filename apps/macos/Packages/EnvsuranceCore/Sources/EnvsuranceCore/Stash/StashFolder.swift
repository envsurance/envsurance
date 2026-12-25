// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Stash/StashFolder.swift (envsurance)

/// The folder a restore made for its stashed copies, inside one the user picked.
public struct StashFolder: Codable, Sendable, Hashable {
    /// The folder the user picked.
    public var picked: PickedFolder
    /// The name of the folder made in it, such as `Envsurance stash 2026-12-24_13-48-00`.
    public var name: String

    /// The folder `name` in `picked`.
    public init(picked: PickedFolder, name: String) {
        self.picked = picked
        self.name = name
    }
}
