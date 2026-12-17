// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/ScanResult.swift (envsurance)

/// What a scan found, and what it could not read.
public struct ScanResult: Sendable, Hashable {
    /// Every file the rules selected, each once.
    public var files: [FoundFile]
    /// Every folder that holds a Git repository, each once, whatever the rules select.
    public var projects: [ProjectFolder]
    /// Folders and files the scan could not read, in words.
    public var warnings: [String]

    /// A result that holds these files, projects and warnings.
    public init(files: [FoundFile] = [], projects: [ProjectFolder] = [], warnings: [String] = []) {
        self.files = files
        self.projects = projects
        self.warnings = warnings
    }

    /// The files a snapshot takes, and the ones it leaves out because they are larger than `maxBytes`.
    public func split(maxBytes: Int) -> (kept: [FoundFile], tooLarge: [FoundFile]) {
        (files.filter { $0.size <= maxBytes }, files.filter { $0.size > maxBytes })
    }
}
