// Packages/EnvsuranceCore/Sources/EnvsuranceCore/ScanResult.swift (envsurance)

/// What a scan found, and what it could not read.
public struct ScanResult: Sendable, Hashable {
    /// Every file the rules selected, each once.
    public var files: [FoundFile]
    /// Folders and files the scan could not read, in words.
    public var warnings: [String]

    /// The files a snapshot takes, and the ones it leaves out because they are larger than `maxBytes`.
    public func split(maxBytes: Int) -> (kept: [FoundFile], tooLarge: [FoundFile]) {
        (files.filter { $0.size <= maxBytes }, files.filter { $0.size > maxBytes })
    }
}
