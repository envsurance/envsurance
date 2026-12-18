// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/ChangeFilterTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// Which changes start a check: the files the selection saves, and folders the scan enters.
@Suite("Changes that matter")
struct ChangeFilterTests {
    private let root = URL(filePath: "/Users/someone/Developer", directoryHint: .isDirectory)

    private func matters(_ path: String, folder: Bool = false, selection: Selection = Selection(presetIDs: ["env"]))
        -> Bool {
        let filter = ChangeFilter(selection: selection, roots: [root])
        return filter.matters(FolderChange(path: "/Users/someone/Developer/" + path, isFolder: folder))
    }

    @Test("A saved file counts; code, templates and files in skipped folders do not")
    func files() {
        let env = matters("app/.env")
        let local = matters("app/config/.env.local")
        let code = matters("app/src/main.swift")
        let template = matters("app/.env.example")
        let inDependencies = matters("app/vendor/node_modules/pkg/.env")
        #expect(env)
        #expect(local)
        #expect(!code)
        #expect(!template)
        #expect(!inDependencies)
    }

    @Test("A folder made, renamed or removed counts, unless the scan never enters it")
    func folders() {
        let project = matters("fresh", folder: true)
        let inside = matters("app/config", folder: true)
        let dependencies = matters("app/node_modules", folder: true)
        let whole = matters("", folder: true)
        #expect(project)
        #expect(inside)
        #expect(!dependencies)
        #expect(whole)
    }

    @Test("A change outside every watched folder does not count, nor one in a folder whose name only starts alike")
    func outside() {
        let filter = ChangeFilter(selection: Selection(presetIDs: ["env"]), roots: [root])
        let elsewhere = filter.matters(FolderChange(path: "/Users/someone/Documents/.env", isFolder: false))
        let lookalike = filter.matters(FolderChange(path: "/Users/someone/Developer2/.env", isFolder: false))
        #expect(!elsewhere)
        #expect(!lookalike)
    }

    @Test("macOS can name a watched place with or without the start of the data volume")
    func dataVolume() {
        let filter = ChangeFilter(selection: Selection(presetIDs: ["env"]), roots: [root])
        let prefixed = filter.matters(
            FolderChange(path: "/System/Volumes/Data/Users/someone/Developer/app/.env", isFolder: false)
        )
        let fromData = ChangeFilter(
            selection: Selection(presetIDs: ["env"]),
            roots: [URL(filePath: "/System/Volumes/Data/Users/someone/Developer", directoryHint: .isDirectory)]
        )
        let plain = fromData.matters(FolderChange(path: "/Users/someone/Developer/app/.env", isFolder: false))
        #expect(prefixed)
        #expect(plain)
    }

    @Test("A change inside a watched folder is told apart from one a backup saves")
    func inside() {
        let filter = ChangeFilter(selection: Selection(presetIDs: ["env"]), roots: [root])
        let code = FolderChange(path: "/Users/someone/Developer/app/src/main.swift", isFolder: false)
        let elsewhere = FolderChange(path: "/Users/someone/Documents/.env", isFolder: false)
        #expect(filter.contains(code))
        #expect(!filter.matters(code))
        #expect(!filter.contains(elsewhere))
    }

    @Test("The user's own patterns and skips count the same way")
    func ownRules() {
        let selection = Selection(presetIDs: [], patterns: ["*.key"], skips: ["archive/"])
        let key = matters("app/server.key", selection: selection)
        let skipped = matters("archive/old.key", selection: selection)
        let env = matters("app/.env", selection: selection)
        #expect(key)
        #expect(!skipped)
        #expect(!env)
    }
}
