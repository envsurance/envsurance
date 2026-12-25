// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Destination.swift (envsurance)
import Foundation

/// Where snapshots go: the folder the user picked, with an Envsurance folder inside it, and inside that one
/// folder per Mac, so two Macs that back up to the same place never mix their snapshots.
public struct Destination: Codable, Sendable, Hashable {
    /// The tile the user chose in setup.
    public var service: CloudService
    /// The folder the user picked.
    public var folder: PickedFolder
    /// The name of this Mac's folder, fixed at setup, so renaming the Mac later starts no new folder.
    public var macFolderName: String

    /// The name of the folder the app makes inside the picked one.
    public static let appFolderName = "Envsurance"

    /// Snapshots go to this destination, into a folder named after this Mac.
    public init(service: CloudService, folder: PickedFolder, macFolderName: String) {
        self.service = service
        self.folder = folder
        self.macFolderName = macFolderName
    }

    /// The folder this Mac's snapshots go into, inside `picked`, the resolved location of `folder`.
    public func snapshotFolder(in picked: URL) -> URL {
        Destination.snapshotFolder(in: picked, macFolderName: macFolderName)
    }

    /// The folder the snapshots of the Mac with this folder name go into, inside `picked`.
    public static func snapshotFolder(in picked: URL, macFolderName: String) -> URL {
        picked
            .appending(path: Destination.appFolderName, directoryHint: .isDirectory)
            .appending(path: macFolderName, directoryHint: .isDirectory)
    }

    /// A Mac's name made safe as a folder name: no slash, no colon, no leading dot, no blank ends, and never
    /// empty.
    public static func folderName(forMacNamed name: String) -> String {
        let replaced = String(name.map { $0 == "/" || $0 == ":" ? "-" : $0 })
        let trimmed = replaced.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = String(trimmed.drop(while: { $0 == "." }))
        return visible.isEmpty ? "Mac" : visible
    }
}
