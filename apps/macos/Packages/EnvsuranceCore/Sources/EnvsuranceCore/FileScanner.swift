// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/FileScanner.swift (envsurance)
import Foundation

/// Walks the watched folders and returns every file the rules select, and every project it passes.
///
/// It opens no file. It never follows a symbolic link and never selects one. A folder that a `!`
/// rule names is not entered. A folder that holds a `.git` folder or file is a project, whether or not
/// the rules select anything in it. When watched folders overlap, each file and each project comes back once.
public struct FileScanner: Sendable {
    /// The rules it applies.
    public let rules: FileRules

    /// A scanner for these rules.
    public init(rules: FileRules) {
        self.rules = rules
    }

    /// Every file the rules select in `roots`, and every project there, in no set order.
    public func scan(_ roots: [URL]) throws -> ScanResult {
        var result = ScanResult()
        var seen = Seen()
        for root in roots {
            try scan(root, into: &result, seen: &seen)
        }
        return result
    }

    /// The same scan, away from the caller's actor: this package leaves an `async` function free to run on
    /// any thread, so a scan of a large folder never holds up the app's main thread.
    public func scanInBackground(_ roots: [URL]) async throws -> ScanResult {
        try scan(roots)
    }

    /// A folder's path for telling folders apart: standardized, without a slash at the end.
    private static func key(of folder: URL) -> String {
        let path = folder.standardizedFileURL.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    /// The paths a scan has already returned, so overlapping watched folders give each item once.
    private struct Seen {
        var files = Set<String>()
        var projects = Set<String>()
    }

    private func scan(_ root: URL, into result: inout ScanResult, seen: inout Seen) throws {
        let manager = FileManager.default
        let rootPath = root.path(percentEncoded: false)
        var isFolder: ObjCBool = false
        guard manager.fileExists(atPath: rootPath, isDirectory: &isFolder), isFolder.boolValue else {
            throw ScanError.missingFolder(rootPath)
        }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        var pending: [(folder: URL, names: [String])] = [(folder: root, names: [])]
        while let next = pending.popLast() {
            let entries: [URL]
            do {
                entries = try manager.contentsOfDirectory(
                    at: next.folder,
                    includingPropertiesForKeys: Array(keys),
                    options: []
                )
            } catch {
                // The watched folder itself has to be readable. A folder inside it that is not becomes a warning.
                if next.names.isEmpty {
                    throw ScanError.unreadableFolder(rootPath)
                }
                result.warnings.append("could not read \(next.folder.path(percentEncoded: false))")
                continue
            }
            let lowered = next.names.map { $0.lowercased() }
            let insideSavedFolder = rules.savesEverything(in: lowered)
            for entry in entries {
                let name = entry.lastPathComponent
                let values: URLResourceValues
                do {
                    values = try entry.resourceValues(forKeys: keys)
                } catch {
                    result.warnings.append("could not read \(entry.path(percentEncoded: false))")
                    continue
                }
                if values.isSymbolicLink == true {
                    continue
                }
                if name.lowercased() == ".git", values.isDirectory == true || values.isRegularFile == true {
                    // A repository: the folder that holds it is a project. A .git file stands for a worktree.
                    if seen.projects.insert(FileScanner.key(of: next.folder)).inserted {
                        result.projects.append(ProjectFolder(root: root, components: next.names, url: next.folder))
                    }
                }
                let path = lowered + [name.lowercased()]
                if values.isDirectory == true {
                    if !rules.skipsFolder(path) {
                        pending.append((folder: entry, names: next.names + [name]))
                    }
                    continue
                }
                guard values.isRegularFile == true, rules.savesFile(path, insideSavedFolder: insideSavedFolder) else {
                    continue
                }
                guard seen.files.insert(entry.standardizedFileURL.path(percentEncoded: false)).inserted else {
                    continue
                }
                result.files.append(
                    FoundFile(root: root, components: next.names + [name], url: entry, size: values.fileSize ?? 0)
                )
            }
        }
    }
}
