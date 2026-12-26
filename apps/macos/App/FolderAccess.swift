// apps/macos/App/FolderAccess.swift (envsurance)
import EnvsuranceCore
import Foundation

/// Folders reached through their security-scoped bookmarks, with their scopes open until `close()`. The
/// sandbox lets the app into a folder the user picked only this way, and only while the scope is open.
final class FolderAccess {
    private var urls: [PickedFolder.ID: URL] = [:]
    private var scoped: [URL] = []
    /// Folders whose bookmark went stale or whose path changed, with a fresh bookmark: the settings take them.
    private(set) var refreshed: [PickedFolder] = []

    private init() {}

    /// A folder the user just picked or dropped, with a bookmark to come back to it.
    static func bookmark(for url: URL) throws -> PickedFolder {
        do {
            let data = try url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            return PickedFolder(path: url.path(percentEncoded: false), bookmark: data)
        } catch {
            throw AppProblem.folderNotKept(url.path(percentEncoded: false))
        }
    }

    /// Opens every folder. Throws when a bookmark no longer finds its folder, after closing what it opened.
    static func open(_ folders: [PickedFolder]) throws -> FolderAccess {
        let access = FolderAccess()
        for folder in folders {
            var stale = false
            let url: URL
            do {
                url = try URL(
                    resolvingBookmarkData: folder.bookmark,
                    options: [.withSecurityScope],
                    relativeTo: nil,
                    bookmarkDataIsStale: &stale
                )
            } catch {
                access.close()
                throw AppProblem.folderGone(folder.path)
            }
            // False for a URL that needs no scope, such as one the open panel just gave: nothing to close then.
            if url.startAccessingSecurityScopedResource() {
                access.scoped.append(url)
            }
            access.urls[folder.id] = url
            let path = url.path(percentEncoded: false)
            if stale || path != folder.path {
                // A failed refresh keeps the old bookmark, which still found the folder this time.
                if let data = try? url.bookmarkData(
                    options: [.withSecurityScope],
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                ) {
                    access.refreshed.append(PickedFolder(id: folder.id, path: path, bookmark: data))
                }
            }
        }
        return access
    }

    /// Where the folder with this id is now.
    func url(for id: PickedFolder.ID) -> URL? {
        urls[id]
    }

    /// Where each of `folders` is now, with its id, for the ones that are open.
    func roots(of folders: [PickedFolder]) -> [WatchedRoot] {
        folders.compactMap { folder in
            url(for: folder.id).map { WatchedRoot(id: folder.id, url: $0) }
        }
    }

    /// Closes every scope this opened.
    func close() {
        for url in scoped {
            url.stopAccessingSecurityScopedResource()
        }
        scoped = []
    }
}
