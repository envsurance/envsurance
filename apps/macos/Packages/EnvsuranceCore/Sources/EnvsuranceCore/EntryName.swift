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
}
