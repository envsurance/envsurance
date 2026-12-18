// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/SyncedFolder.swift (envsurance)
import Foundation

/// Whether a folder syncs to a cloud, where anything unencrypted put in it would be uploaded: iCloud Drive,
/// with Desktop and Documents when they sync to it, and the providers under the home folder's
/// Library/CloudStorage, such as Google Drive, Dropbox and OneDrive.
public enum SyncedFolder {
    /// Whether `folder`, or the place a new folder inside it would go, syncs to a cloud.
    public static func isSynced(_ folder: URL, home: URL) -> Bool {
        if isSyncedByPath(folder, home: home) {
            return true
        }
        // A folder whose state cannot be read is taken as not syncing; the path rules above still apply.
        let values = try? folder.resourceValues(forKeys: [.isUbiquitousItemKey])
        return values?.isUbiquitousItem == true
    }

    /// The rules that need nothing but the path: iCloud Drive's own folder and the cloud providers' folders.
    static func isSyncedByPath(_ folder: URL, home: URL) -> Bool {
        let path = folder.standardizedFileURL.path(percentEncoded: false)
        let library = home.appending(path: "Library", directoryHint: .isDirectory)
            .standardizedFileURL.path(percentEncoded: false)
        let base = library.hasSuffix("/") ? library : library + "/"
        let synced = [base + "Mobile Documents", base + "CloudStorage"]
        return synced.contains { path == $0 || path.hasPrefix($0 + "/") }
    }
}
