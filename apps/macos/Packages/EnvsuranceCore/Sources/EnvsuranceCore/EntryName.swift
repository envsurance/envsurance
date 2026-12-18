// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/EntryName.swift (envsurance)
import Foundation

/// The name a file gets in a snapshot's archive, as shared/FORMAT.md sets it: its path relative to the home
/// folder, or `_outside_home/` and its full path without the leading slash.
enum EntryName {
    static let outsideHome = "_outside_home/"

    static func make(for file: URL, home: URL) -> String {
        let path = file.standardizedFileURL.path(percentEncoded: false)
        var homePath = home.standardizedFileURL.path(percentEncoded: false)
        if !homePath.hasSuffix("/") {
            homePath += "/"
        }
        if path.hasPrefix(homePath), path.count > homePath.count {
            return String(path.dropFirst(homePath.count))
        }
        return outsideHome + String(path.drop(while: { $0 == "/" }))
    }

    /// Where a file of this name goes back to on a Mac whose home folder is `home`: the inverse of `make`.
    static func location(of name: String, home: URL) -> URL {
        if name.hasPrefix(outsideHome) {
            return URL(filePath: "/" + String(name.dropFirst(outsideHome.count)), directoryHint: .notDirectory)
        }
        return home.appending(path: name, directoryHint: .notDirectory)
    }
}
