// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/WatchedRoot.swift (envsurance)
import Foundation

/// A watched folder, reached: the id it has in the settings, and the location its bookmark resolved to.
public struct WatchedRoot: Sendable, Hashable {
    /// The id of the folder in the settings.
    public let id: PickedFolder.ID
    /// Where it is now.
    public let url: URL

    /// A watched folder at `url`.
    public init(id: PickedFolder.ID, url: URL) {
        self.id = id
        self.url = url
    }

    /// The path of `place` inside this folder, one name per item: empty for the folder itself, nil for a place
    /// outside it.
    public func components(of place: URL) -> [String]? {
        FolderPath.components(of: place, in: url)
    }

    /// Whether `place` is this folder or inside it.
    func contains(_ place: URL) -> Bool {
        components(of: place) != nil
    }
}
