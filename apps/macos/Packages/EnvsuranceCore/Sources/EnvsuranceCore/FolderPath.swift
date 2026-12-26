// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/FolderPath.swift (envsurance)
import Foundation

/// Paths inside a folder, told apart from the paths of another folder whose name starts the same way.
enum FolderPath {
    /// The path of `place` inside `folder`, one name per item: empty for the folder itself, nil for a place outside it.
    static func components(of place: URL, in folder: URL) -> [String]? {
        let path = withSlash(place)
        let root = withSlash(folder)
        guard path.hasPrefix(root) else {
            return nil
        }
        return path.dropFirst(root.count).split(separator: "/").map(String.init)
    }

    private static func withSlash(_ url: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        return path.hasSuffix("/") ? path : path + "/"
    }
}
