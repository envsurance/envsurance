// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Stash/GitExclude.swift (envsurance)
import Foundation

/// Keeps stashed copies out of Git. A project's `.gitignore` often names `.env.local` and not
/// `.env.local.stashed`, so a copy could end up in a commit. Each repository has a private list of what to ignore,
/// `info/exclude` in its `.git` folder, which is never committed; the copies' names go there.
public enum GitExclude {
    /// The names Git ignores from then on.
    static let patterns = ["*\(StashName.suffix)", "*\(StashName.suffix)-*"]
    /// What says in the list where the names come from.
    static let note = "# Envsurance: copies of files a restore replaced, kept until you have checked it"

    /// Adds the copies' names to the private list of every repository that holds one of `files`, and returns the
    /// files in a repository whose list could not be changed. A repository is looked for inside `folders` only, the
    /// folders Envsurance can reach.
    public static func hide(_ files: [URL], within folders: [URL]) -> [URL] {
        var answers: [URL: Bool] = [:]
        return files.filter { file in
            guard let repository = repository(holding: file, within: folders) else {
                return false
            }
            if let isHidden = answers[repository] {
                return !isHidden
            }
            let isHidden = gitFolder(of: repository).map(exclude) ?? false
            answers[repository] = isHidden
            return !isHidden
        }
    }

    /// The closest folder above `file`, inside `folders`, that holds a `.git` folder or file.
    private static func repository(holding file: URL, within folders: [URL]) -> URL? {
        let tops = folders.map { WatchedRoot(id: UUID(), url: $0) }
        var folder = file.standardizedFileURL.deletingLastPathComponent()
        while tops.contains(where: { $0.contains(folder) }) {
            let git = folder.appending(path: ".git", directoryHint: .notDirectory)
            if FileManager.default.fileExists(atPath: git.path(percentEncoded: false)) {
                return folder
            }
            let above = folder.deletingLastPathComponent().standardizedFileURL
            guard above != folder else {
                return nil
            }
            folder = above
        }
        return nil
    }

    /// The folder that holds the repository's list: its `.git` folder, or, where `.git` is a file, as in a worktree
    /// or a submodule, the folder that file names, and from there the one a worktree shares with its repository.
    private static func gitFolder(of repository: URL) -> URL? {
        let git = repository.appending(path: ".git", directoryHint: .notDirectory)
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: git.path(percentEncoded: false), isDirectory: &isFolder) else {
            return nil
        }
        if isFolder.boolValue {
            return git
        }
        let start = "gitdir:"
        guard let text = firstLine(of: git), text.hasPrefix(start) else {
            return nil
        }
        let place = text.dropFirst(start.count).trimmingCharacters(in: .whitespaces)
        let own = URL(filePath: place, directoryHint: .isDirectory, relativeTo: repository).standardizedFileURL
        guard let shared = firstLine(of: own.appending(path: "commondir", directoryHint: .notDirectory)) else {
            return own
        }
        return URL(filePath: shared, directoryHint: .isDirectory, relativeTo: own).standardizedFileURL
    }

    private static func firstLine(of file: URL) -> String? {
        guard let data = FileManager.default.contents(atPath: file.path(percentEncoded: false)) else {
            return nil
        }
        return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).first.map(String.init)
    }

    /// Adds the names to the list in `gitFolder` that are not there yet, after what the user has in it. Returns
    /// whether the list holds them all.
    private static func exclude(in gitFolder: URL) -> Bool {
        let manager = FileManager.default
        let folder = gitFolder.appending(path: "info", directoryHint: .isDirectory)
        let list = folder.appending(path: "exclude", directoryHint: .notDirectory)
        let held = manager.contents(atPath: list.path(percentEncoded: false)) ?? Data()
        let lines = String(decoding: held, as: UTF8.self).split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        let missing = patterns.filter { !lines.contains($0) }
        guard !missing.isEmpty else {
            return true
        }
        let startsNewLine = held.isEmpty || held.last == UInt8(ascii: "\n")
        let added = (startsNewLine ? "" : "\n") + ([note] + missing).joined(separator: "\n") + "\n"
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            guard manager.fileExists(atPath: list.path(percentEncoded: false)) else {
                try Data(added.utf8).write(to: list)
                return true
            }
            let handle = try FileHandle(forWritingTo: list)
            defer {
                // What was written is written. A handle that fails to close loses nothing.
                try? handle.close()
            }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(added.utf8))
            return true
        } catch {
            return false
        }
    }
}
