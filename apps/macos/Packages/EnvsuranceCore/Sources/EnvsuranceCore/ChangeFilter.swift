// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/ChangeFilter.swift (envsurance)
import Foundation

/// Which changes can change a backup, so that editing code never starts a check and saving a `.env` file
/// always does. A file counts when the selection saves it; a folder made, renamed or removed counts unless the
/// scan never enters it, since it can bring files in or take them away.
public struct ChangeFilter: Sendable {
    private let rules: FileRules
    /// Each watched folder's path as given and as macOS reports it, ending in a slash.
    private let roots: [String]

    /// A filter for `selection` in the watched folders `roots`.
    public init(selection: Selection, roots: [URL]) {
        rules = selection.rules
        self.roots = roots.flatMap(ChangeFilter.forms(of:))
    }

    /// The volume that holds the user's folders. macOS can name a place on it with or without this start.
    private static let dataVolume = "/System/Volumes/Data"

    /// The ways macOS can name a watched folder: as given, with links resolved, under /private for the system
    /// folders that link there, which file system events name by their real place, and with or without the start
    /// of the data volume.
    private static func forms(of root: URL) -> [String] {
        let given = root.standardizedFileURL.path(percentEncoded: false)
        let resolved = root.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        var forms = [given, resolved]
        for path in [given, resolved] {
            if ["/var/", "/tmp/", "/etc/"].contains(where: { path.hasPrefix($0) }) {
                forms.append("/private" + path)
            }
            if path.hasPrefix(dataVolume + "/") {
                forms.append(String(path.dropFirst(dataVolume.count)))
            } else {
                forms.append(dataVolume + path)
            }
        }
        return Array(Set(forms.map { $0.hasSuffix("/") ? $0 : $0 + "/" }))
    }

    /// Whether `change` is inside a watched folder, whatever the backup saves there. File system events name only
    /// places inside the folders they watch, so a change outside all of them means macOS named a folder in a way
    /// this filter does not know.
    public func contains(_ change: FolderChange) -> Bool {
        components(of: change.path) != nil
    }

    /// Whether `change` can change what the next backup saves.
    public func matters(_ change: FolderChange) -> Bool {
        guard let path = components(of: change.path) else {
            return false
        }
        let lowered = path.map { $0.lowercased() }
        if change.isFolder {
            return !Selection.isSkipped(lowered, by: rules)
        }
        return !lowered.isEmpty && Selection.saves(path: lowered, by: rules)
    }

    /// The path inside the watched folder that holds `path`, or nil when no watched folder does.
    private func components(of path: String) -> [String]? {
        let place = path.hasSuffix("/") ? path : path + "/"
        guard let root = roots.filter({ place.hasPrefix($0) }).max(by: { $0.count < $1.count }) else {
            return nil
        }
        return place.dropFirst(root.count).split(separator: "/").map(String.init)
    }
}
