// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/CloudService+Guess.swift (envsurance)
import Foundation

extension CloudService {
    /// The service whose folder `folder` is in, judged by where the service's Mac app keeps its folders: iCloud
    /// Drive under Library/Mobile Documents, the others under Library/CloudStorage, one folder per account named
    /// after the service. Any other folder is `.other`.
    public static func guess(for folder: URL, home: URL) -> CloudService {
        let path = folder.standardizedFileURL.path(percentEncoded: false)
        let library = home.appending(path: "Library", directoryHint: .isDirectory)
            .standardizedFileURL.path(percentEncoded: false)
        let base = library.hasSuffix("/") ? library : library + "/"
        if path.hasPrefix(base + "Mobile Documents/") || path == base + "Mobile Documents" {
            return .iCloudDrive
        }
        guard path.hasPrefix(base + "CloudStorage/") else {
            return .other
        }
        let account = path.dropFirst((base + "CloudStorage/").count).prefix { $0 != "/" }.lowercased()
        if account.hasPrefix("googledrive") {
            return .googleDrive
        }
        if account.hasPrefix("dropbox") {
            return .dropbox
        }
        if account.hasPrefix("onedrive") {
            return .oneDrive
        }
        return .other
    }
}
