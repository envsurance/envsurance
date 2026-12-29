// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/Stash/GitExcludeTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// Stashed copies stay out of Git through each repository's private list, which Git itself then reads.
@Suite("Stashed copies and Git")
struct GitExcludeTests {
    static func git(_ arguments: [String], in folder: URL) async throws -> Shell.Result {
        try await Shell.run("/usr/bin/git", ["-C", folder.path(percentEncoded: false)] + arguments)
    }

    static func text(_ file: URL) throws -> String {
        try String(decoding: Data(contentsOf: file), as: UTF8.self)
    }

    @Test("Git ignores the copies in a repository whose own rules don't name them, and the list is changed once")
    func ignored() async throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let repository = try base.folder("Developer/app")
        let made = try await Self.git(["init", "--quiet"], in: repository)
        try #require(made.status == 0, "\(made.errors)")
        try base.write(["Developer/app/.gitignore": ".env.local\n", "Developer/app/web/.env.local.stashed": "B=1\n"])
        let copy = repository.appending(path: "web/.env.local.stashed", directoryHint: .notDirectory)
        let before = try await Self.git(["status", "--porcelain"], in: repository)
        #expect(before.text.contains("web/"))
        let root = base.url.appending(path: "Developer", directoryHint: .isDirectory)
        #expect(GitExclude.hide([copy], within: [root]).isEmpty)
        let after = try await Self.git(["status", "--porcelain"], in: repository)
        #expect(!after.text.contains("web/"))
        for name in ["web/.env.stashed", "web/.env.stashed-2"] {
            let copied = try await Self.git(["check-ignore", "--quiet", name], in: repository)
            #expect(copied.status == 0, "\(name)")
        }
        let own = try await Self.git(["check-ignore", "--quiet", "web/.env"], in: repository)
        #expect(own.status == 1)
        let list = repository.appending(path: ".git/info/exclude")
        let once = try Self.text(list)
        #expect(GitExclude.hide([copy], within: [root]).isEmpty)
        #expect(try Self.text(list) == once)
    }

    @Test("What the user has in the list stays, and a list that is missing is made")
    func keepsTheList() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        try base.write(["one/.git/info/exclude": "mine\n*.stashed", "two/.git/HEAD": "ref: refs/heads/main\n"])
        let copies = ["one/.env.stashed", "two/.env.stashed"].map { base.url.appending(path: $0) }
        #expect(GitExclude.hide(copies, within: [base.url]).isEmpty)
        let one = try Self.text(base.url.appending(path: "one/.git/info/exclude"))
        #expect(one == "mine\n*.stashed\n\(GitExclude.note)\n*.stashed-*\n")
        let two = try Self.text(base.url.appending(path: "two/.git/info/exclude"))
        #expect(two == "\(GitExclude.note)\n*.stashed\n*.stashed-*\n")
    }

    @Test("A worktree uses its repository's list, and a submodule its own")
    func linkedFolders() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        try base.write([
            "app/.git/HEAD": "ref: refs/heads/main\n",
            "app/.git/worktrees/feature/commondir": "../..\n",
            "feature/.git": "gitdir: ../app/.git/worktrees/feature\n",
            "app/.git/modules/lib/HEAD": "ref: refs/heads/main\n",
            "app/lib/.git": "gitdir: ../.git/modules/lib\n",
        ])
        let copies = ["feature/.env.stashed", "app/lib/.env.stashed"].map { base.url.appending(path: $0) }
        #expect(GitExclude.hide(copies, within: [base.url]).isEmpty)
        #expect(try Self.text(base.url.appending(path: "app/.git/info/exclude")).contains("*.stashed\n"))
        #expect(try Self.text(base.url.appending(path: "app/.git/modules/lib/info/exclude")).contains("*.stashed\n"))
    }

    @Test("A copy in no repository needs nothing, and one whose repository's list can't change is named")
    func outsideAndRefused() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        // The list's folder can't be made where a file has its name.
        try base.write(["app/.git/info": "a file", "above/.git/HEAD": "ref: refs/heads/main\n"])
        let plain = base.url.appending(path: "notes/.env.stashed", directoryHint: .notDirectory)
        let refused = base.url.appending(path: "app/web/.env.stashed", directoryHint: .notDirectory)
        #expect(GitExclude.hide([plain, refused], within: [base.url]) == [refused])
        // A repository above the folders Envsurance can reach is one it can't see.
        let inside = base.url.appending(path: "above/web", directoryHint: .isDirectory)
        #expect(GitExclude.hide([inside.appending(path: ".env.stashed")], within: [inside]).isEmpty)
        let above = base.url.appending(path: "above/.git/info").path(percentEncoded: false)
        #expect(!FileManager.default.fileExists(atPath: above))
    }
}
