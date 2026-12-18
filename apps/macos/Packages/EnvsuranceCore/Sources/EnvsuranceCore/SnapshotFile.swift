// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/SnapshotFile.swift (envsurance)
import Foundation

/// A snapshot in a backup folder, known by its name: the Mac it came from, when it was taken, and its size.
/// Listing needs no key: nothing inside a snapshot is read.
public struct SnapshotFile: Sendable, Hashable, Identifiable {
    /// The name of the folder of the Mac that took it.
    public let mac: String
    /// Where it is.
    public let url: URL
    /// When it was taken, from its name.
    public let date: Date
    /// Its size in bytes.
    public let bytes: Int

    /// A snapshot found at `url`.
    public init(mac: String, url: URL, date: Date, bytes: Int) {
        self.mac = mac
        self.url = url
        self.date = date
        self.bytes = bytes
    }

    /// The Mac's folder and the file name, unique in a backup folder.
    public var id: String {
        mac + "/" + url.lastPathComponent
    }

    /// Its file name, such as `env-2026-12-17_09-30-00.tar.gz.age`.
    public var fileName: String {
        url.lastPathComponent
    }

    /// Every snapshot in `picked`, the folder the user chose for backups: inside its Envsurance folder, one
    /// folder per Mac. Newest first. A file whose name is not a snapshot's is passed over, and a backup folder
    /// with no Envsurance folder yet holds none.
    public static func list(in picked: URL, timeZone: TimeZone = .current) throws -> [SnapshotFile] {
        let manager = FileManager.default
        let appFolder = picked.appending(path: Destination.appFolderName, directoryHint: .isDirectory)
        guard manager.fileExists(atPath: appFolder.path(percentEncoded: false)) else {
            return []
        }
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        var found: [SnapshotFile] = []
        let macs = try manager.contentsOfDirectory(at: appFolder, includingPropertiesForKeys: keys,
                                                   options: [.skipsHiddenFiles])
        // A Mac's folder is a folder: a file beside them, or one whose kind cannot be read, is passed over.
        for macFolder in macs where (try? macFolder.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
            // A folder that cannot be read lists nothing; the others still do.
            let files = (try? manager.contentsOfDirectory(at: macFolder, includingPropertiesForKeys: keys,
                                                          options: [.skipsHiddenFiles])) ?? []
            for file in files {
                guard let date = SnapshotName.date(of: file.lastPathComponent, timeZone: timeZone) else {
                    continue
                }
                // A size that cannot be read shows as zero; the snapshot is listed all the same.
                let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                found.append(SnapshotFile(mac: macFolder.lastPathComponent, url: file, date: date, bytes: bytes))
            }
        }
        return found.sorted { $0.date == $1.date ? $0.id > $1.id : $0.date > $1.date }
    }
}
