// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/CloudService.swift (envsurance)

/// Where setup offers to put snapshots: a folder that a cloud app already syncs, or any other folder.
public enum CloudService: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case googleDrive
    case iCloudDrive
    case dropbox
    case oneDrive
    case other

    public var id: String { rawValue }

    /// Where the folder picker opens, inside the home folder: where the service's Mac app keeps its folder.
    /// macOS 12.5 and later keep Google Drive, Dropbox and OneDrive under Library/CloudStorage, one folder
    /// per account, so the picker opens there and the user picks theirs.
    public var startFolder: String? {
        switch self {
        case .googleDrive, .dropbox, .oneDrive:
            return "Library/CloudStorage"
        case .iCloudDrive:
            return "Library/Mobile Documents/com~apple~CloudDocs"
        case .other:
            return nil
        }
    }
}
