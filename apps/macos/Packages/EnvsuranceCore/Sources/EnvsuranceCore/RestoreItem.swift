// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/RestoreItem.swift (envsurance)
import Foundation

/// A file in an opened snapshot: where it goes back to on this Mac, and how it compares with what is there now.
public struct RestoreItem: Sendable, Hashable, Identifiable {
    /// How the file in the snapshot compares with this Mac now.
    public enum State: Sendable, Hashable {
        /// The file on this Mac holds the same bytes.
        case same
        /// The file on this Mac holds other bytes.
        case changed
        /// No file is there now.
        case missing
        /// Envsurance may not look there: the place is outside every folder it can reach right now.
        case noAccess
    }

    /// The file as the snapshot holds it.
    public let entry: TarEntry
    /// Where it goes back to.
    public let location: URL
    /// How it compares with this Mac now.
    public let state: State

    /// Its name in the snapshot, which is unique there.
    public var id: String {
        entry.name
    }

    /// Whether a restore should take it unless the user says otherwise: it changed or is gone.
    public var isTickedAtFirst: Bool {
        state == .changed || state == .missing
    }

    /// A file with its place and state.
    public init(entry: TarEntry, location: URL, state: State) {
        self.entry = entry
        self.location = location
        self.state = state
    }

    /// Whether the user has to hear that files lie outside the folders Envsurance may write to. Where those folders
    /// can be allowed on the spot, as in setup's restore, one such file is enough: on a new Mac no folder is allowed
    /// yet, so none of the files is ticked, and allowing their folders is the way on. Elsewhere it takes a ticked one.
    public static func needsFolders(for items: [RestoreItem], ticked: Set<ID>, canAllow: Bool) -> Bool {
        items.contains { $0.state == .noAccess && (canAllow || ticked.contains($0.id)) }
    }

    /// Each entry with its place on a Mac with this home folder, compared with what is there. A place outside
    /// every folder in `reachable` is not looked at; with `reachable` nil, every place is.
    public static func compare(_ entries: [TarEntry], home: URL, reachable: [URL]?) -> [RestoreItem] {
        entries.map { entry in
            let location = EntryName.location(of: entry.name, home: home)
            let path = location.standardizedFileURL.path(percentEncoded: false)
            if let reachable, !reachable.contains(where: { FolderPath.components(of: location, in: $0) != nil }) {
                return RestoreItem(entry: entry, location: location, state: .noAccess)
            }
            guard FileManager.default.fileExists(atPath: path) else {
                return RestoreItem(entry: entry, location: location, state: .missing)
            }
            guard let current = FileManager.default.contents(atPath: path) else {
                return RestoreItem(entry: entry, location: location, state: .noAccess)
            }
            return RestoreItem(entry: entry, location: location, state: current == entry.contents ? .same : .changed)
        }
    }
}
