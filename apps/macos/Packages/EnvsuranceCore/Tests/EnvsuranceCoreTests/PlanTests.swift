// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/PlanTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// The tree under Leave out, and what ticking and unticking its rows leaves out.
@Suite("Plan and leave out")
struct PlanTests {
    private let folderID = UUID()
    private let root = URL(filePath: "/Users/someone/Developer", directoryHint: .isDirectory)

    private func file(_ path: String) -> FoundFile {
        let components = path.split(separator: "/").map(String.init)
        return FoundFile(root: root, components: components, url: root.appending(path: path), size: 1)
    }

    private func makeScan() -> ScanResult {
        ScanResult(
            files: [
                file("app/.env"), file("app/config/.env.local"), file("app/config/keys/server.pem"),
                file("tools/b10.env"), file("tools/b2.env"), file("tools/B1.env"), file("top.env"),
            ],
            projects: [ProjectFolder(root: root, components: ["app"], url: root.appending(path: "app"))]
        )
    }

    private func makePlan(_ leftOut: [LeftOut]) -> BackupPlan {
        BackupPlan(scan: makeScan(), roots: [WatchedRoot(id: folderID, url: root)], leftOut: leftOut)
    }

    @Test("One row per watched folder: projects and folders first, then files, each in Finder's order")
    func shape() throws {
        let plan = makePlan([])
        let top = try #require(plan.nodes.first)
        #expect(plan.nodes.count == 1)
        #expect(top.kind == .watchedFolder)
        #expect(top.name == "Developer")
        #expect(top.files == 7)
        #expect(top.children.map(\.name) == ["app", "tools", "top.env"])
        #expect(top.children.map(\.kind) == [.project, .folder, .file])
        #expect(top.children[1].children.map(\.name) == ["B1.env", "b2.env", "b10.env"])
        #expect(top.state == .included)
        #expect(plan.included.count == 7)
        #expect(plan.projectCount == 1)
        #expect(plan.files.first { $0.file.components == ["app", "config", ".env.local"] }?.project == ["app"])
        #expect(plan.files.first { $0.file.components == ["top.env"] }?.project == nil)
        #expect(top.children[2].outlineChildren == nil)
    }

    @Test("A folder left out takes everything in it, and the rows show it")
    func leaveOutFolder() throws {
        let leftOut = LeftOut.toggled([], folderID: folderID, path: ["app", "config"], include: false)
        let plan = makePlan(leftOut)
        #expect(plan.included.count == 5)
        #expect(plan.leftOutCount == 2)
        #expect(plan.projectCount == 1)
        let app = try #require(plan.nodes.first?.children.first)
        #expect(app.state == .mixed)
        let config = try #require(app.children.first)
        #expect(config.name == "config")
        #expect(config.state == .leftOut)
        #expect(config.isLeftOutItself)
        let keys = try #require(config.children.first)
        #expect(keys.isLockedByParent)
        #expect(keys.state == .leftOut)
    }

    @Test("Unticking a folder replaces what was left out inside it; ticking it takes everything back")
    func toggling() {
        var leftOut = LeftOut.toggled([], folderID: folderID, path: ["app", "config"], include: false)
        leftOut = LeftOut.toggled(leftOut, folderID: folderID, path: ["tools", "b2.env"], include: false)
        leftOut = LeftOut.toggled(leftOut, folderID: folderID, path: ["app"], include: false)
        #expect(Set(leftOut) == [
            LeftOut(folderID: folderID, path: ["app"]),
            LeftOut(folderID: folderID, path: ["tools", "b2.env"]),
        ])
        leftOut = LeftOut.toggled(leftOut, folderID: folderID, path: ["app"], include: true)
        #expect(leftOut == [LeftOut(folderID: folderID, path: ["tools", "b2.env"])])
        #expect(LeftOut.covers(leftOut, folderID: folderID, path: ["tools", "b2.env"]))
        #expect(!LeftOut.covers(leftOut, folderID: folderID, path: ["tools"]))
        #expect(!LeftOut.covers(leftOut, folderID: UUID(), path: ["tools", "b2.env"]))
    }

    @Test("Leaving out every project leaves nothing, and the plan says so")
    func everythingLeftOut() throws {
        let plan = makePlan([LeftOut(folderID: folderID, path: [])])
        #expect(plan.included.isEmpty)
        #expect(plan.projectCount == 0)
        let top = try #require(plan.nodes.first)
        #expect(top.state == .leftOut)
        #expect(top.children.map(\.isLockedByParent) == [true, true, true])
    }
}
