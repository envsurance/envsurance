// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/ArrivalsTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// New files and new projects: the first check knows everything it finds; after it, a new file in a known
/// project is backed up and named, and a new project or folder waits for the user.
@Suite("New files and projects")
struct ArrivalsTests {
    private let folderID = UUID()
    private let root = URL(filePath: "/Users/someone/Developer", directoryHint: .isDirectory)

    private func file(_ path: String) -> FoundFile {
        let components = path.split(separator: "/").map(String.init)
        return FoundFile(root: root, components: components, url: root.appending(path: path), size: 1)
    }

    private func project(_ path: String) -> ProjectFolder {
        let components = path.split(separator: "/").map(String.init)
        return ProjectFolder(root: root, components: components, url: root.appending(path: path))
    }

    private func included(_ files: [String], projects: [String]) -> [PlannedFile] {
        let scan = ScanResult(files: files.map { file($0) }, projects: projects.map { project($0) })
        return BackupPlan(scan: scan, roots: [WatchedRoot(id: folderID, url: root)], leftOut: []).included
    }

    @Test("The first check backs up everything it finds, knows it all, and calls nothing new")
    func firstCheck() {
        let files = included(["app/.env", "app/config/.env.local", "notes/.env", "top.env"], projects: ["app"])
        let sorted = Arrivals.sort(
            files,
            knownFiles: nil,
            knownGroups: nil,
            knownFolders: nil,
            rootNames: [folderID: "Developer"]
        )
        #expect(sorted.backUp.count == 4)
        #expect(sorted.arrivals.newFiles.isEmpty)
        #expect(sorted.arrivals.waiting.isEmpty)
        #expect(sorted.arrivals.fileKeys.count == 4)
        let groups = Set(files.map { FileGroup(of: $0) })
        let expectedGroups: Set<FileGroup> = [
            FileGroup(folderID: folderID, path: ["app"], isProject: true),
            FileGroup(folderID: folderID, path: ["notes"], isProject: false),
            FileGroup(folderID: folderID, path: [], isProject: false),
        ]
        #expect(groups == expectedGroups)
        #expect(sorted.arrivals.groupKeys == Set(expectedGroups.map(\.key)))
    }

    @Test("Later, a new file in a known project is backed up and named; a new project waits with its files")
    func laterChecks() {
        let before = included(["app/.env", "top.env"], projects: ["app"])
        let first = Arrivals.sort(
            before,
            knownFiles: nil,
            knownGroups: nil,
            knownFolders: nil,
            rootNames: [folderID: "Developer"]
        )
        let after = included(
            ["app/.env", "app/.env.staging", "top.env", "fresh/.env", "fresh/keys/id.pem", "loose/x.env"],
            projects: ["app", "fresh"]
        )
        let sorted = Arrivals.sort(
            after,
            knownFiles: first.arrivals.fileKeys,
            knownGroups: first.arrivals.groupKeys,
            knownFolders: [folderID],
            rootNames: [folderID: "Developer"]
        )
        let backedUp = sorted.backUp.map { $0.file.components.joined(separator: "/") }
        #expect(backedUp == ["app/.env", "app/.env.staging", "top.env"])
        #expect(sorted.arrivals.newFiles.map(\.path) == ["app/.env.staging"])
        #expect(sorted.arrivals.waiting.map(\.name) == ["fresh", "loose"])
        #expect(sorted.arrivals.waiting.map(\.files) == [2, 1])
        #expect(sorted.arrivals.waiting.map(\.group.isProject) == [true, false])
        #expect(sorted.arrivals.groupKeys.isEmpty)
        let fresh = sorted.arrivals.waiting[0]
        #expect(fresh.leftOut == [LeftOut(folderID: folderID, path: ["fresh"])])
    }

    @Test("Leaving out files that wait right in the watched folder leaves out those files, not the folder")
    func looseFiles() throws {
        let before = included(["app/.env"], projects: ["app"])
        let first = Arrivals.sort(
            before,
            knownFiles: nil,
            knownGroups: nil,
            knownFolders: nil,
            rootNames: [folderID: "Developer"]
        )
        let after = included(["app/.env", "top.env", "other.env"], projects: ["app"])
        let sorted = Arrivals.sort(
            after,
            knownFiles: first.arrivals.fileKeys,
            knownGroups: first.arrivals.groupKeys,
            knownFolders: [folderID],
            rootNames: [folderID: "Developer"]
        )
        let loose = try #require(sorted.arrivals.waiting.first)
        #expect(loose.name == "Developer")
        #expect(loose.leftOut == [
            LeftOut(folderID: folderID, path: ["top.env"]),
            LeftOut(folderID: folderID, path: ["other.env"]),
        ])
    }

    @Test("The groups of a watched folder added since the last check are taken as known, and nothing is new")
    func addedFolder() {
        let added = UUID()
        let addedRoot = URL(filePath: "/Users/someone/Work", directoryHint: .isDirectory)
        let before = included(["app/.env"], projects: ["app"])
        let first = Arrivals.sort(
            before,
            knownFiles: nil,
            knownGroups: nil,
            knownFolders: nil,
            rootNames: [folderID: "Developer"]
        )
        let scan = ScanResult(
            files: [
                file("app/.env"),
                FoundFile(
                    root: addedRoot,
                    components: ["client", ".env"],
                    url: addedRoot.appending(path: "client/.env"),
                    size: 1
                ),
            ],
            projects: [
                project("app"),
                ProjectFolder(root: addedRoot, components: ["client"], url: addedRoot.appending(path: "client")),
            ]
        )
        let roots = [WatchedRoot(id: folderID, url: root), WatchedRoot(id: added, url: addedRoot)]
        let after = BackupPlan(scan: scan, roots: roots, leftOut: []).included
        let sorted = Arrivals.sort(
            after,
            knownFiles: first.arrivals.fileKeys,
            knownGroups: first.arrivals.groupKeys,
            knownFolders: [folderID],
            rootNames: [folderID: "Developer", added: "Work"]
        )
        #expect(sorted.backUp.count == 2)
        #expect(sorted.arrivals.newFiles.isEmpty)
        #expect(sorted.arrivals.waiting.isEmpty)
        let client = FileGroup(folderID: added, path: ["client"], isProject: true)
        #expect(sorted.arrivals.groupKeys == [client.key])
    }

    @Test("Keys hold no path, and files and groups at the same place get different keys")
    func keys() {
        let files = included(["app/.env"], projects: ["app"])
        let fileKey = FileGroup.key(of: files[0])
        let groupKey = FileGroup(of: files[0]).key
        #expect(fileKey.count == 64)
        #expect(!fileKey.contains("app"))
        #expect(fileKey != groupKey)
        let sameGroup = FileGroup(folderID: folderID, path: ["app"], isProject: true).key
        #expect(groupKey == sameGroup)
    }
}
