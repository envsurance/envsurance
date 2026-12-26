// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/FileGroup.swift (envsurance)
import CryptoKit
import Foundation

/// What new files are judged by: the project a file is in, or, for a file in no project, the first folder
/// inside the watched folder, or the watched folder itself for a file right in it. A new file in a group
/// Envsurance already backs up goes into the next backup on its own; a group it has never seen waits for the
/// user to include it or leave it out.
public struct FileGroup: Sendable, Hashable {
    /// The watched folder it is in.
    public let folderID: PickedFolder.ID
    /// Its path inside that folder. Empty for the watched folder itself.
    public let path: [String]
    /// Whether it is a project, a folder that holds a Git repository.
    public let isProject: Bool

    /// The group at `path` in the watched folder `folderID`.
    public init(folderID: PickedFolder.ID, path: [String], isProject: Bool) {
        self.folderID = folderID
        self.path = path
        self.isProject = isProject
    }

    /// The group of a planned file.
    public init(of file: PlannedFile) {
        if let project = file.project {
            self.init(folderID: file.folderID, path: project, isProject: true)
        } else {
            let components = file.file.components
            self.init(folderID: file.folderID, path: components.count > 1 ? [components[0]] : [], isProject: false)
        }
    }

    /// How the settings remember this group: a SHA-256 of its place, so they hold no path.
    public var key: String {
        FileGroup.key(kind: "group", folderID: folderID, path: path)
    }

    /// How the settings remember a file: a SHA-256 of its place, so they hold no path.
    public static func key(of file: PlannedFile) -> String {
        key(kind: "file", folderID: file.folderID, path: file.file.components)
    }

    /// The SHA-256 of a place inside a watched folder, told apart by what is there.
    static func key(kind: String, folderID: PickedFolder.ID, path: [String]) -> String {
        let place = ([kind, folderID.uuidString] + path).joined(separator: "/")
        return Fingerprint.hex(Data(SHA256.hash(data: Data(place.utf8))))
    }
}
