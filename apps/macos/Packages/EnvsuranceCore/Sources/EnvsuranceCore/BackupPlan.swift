// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/BackupPlan.swift (envsurance)
import Foundation

/// What a snapshot takes: every file the selection saves, which of them the user left out, the projects they
/// come from, and the tree that Leave out shows.
public struct BackupPlan: Sendable {
    /// Every file the selection saves, left out or not, in the scan's order.
    public let files: [PlannedFile]
    /// The tree: one row per watched folder, each holding the folders and files the selection saves.
    public let nodes: [PlanNode]

    /// The plan for a scan made with the selection's rules, over `roots`, with `leftOut` applied.
    public init(scan: ScanResult, roots: [WatchedRoot], leftOut: [LeftOut]) {
        var idOfRoot: [URL: PickedFolder.ID] = [:]
        for root in roots {
            idOfRoot[root.url] = root.id
        }
        var projectsOfRoot: [PickedFolder.ID: [[String]]] = [:]
        for project in scan.projects {
            if let id = idOfRoot[project.root] {
                projectsOfRoot[id, default: []].append(project.components)
            }
        }
        var planned: [PlannedFile] = []
        for file in scan.files {
            guard let id = idOfRoot[file.root] else {
                continue
            }
            let folders = Array(file.components.dropLast())
            let project = (projectsOfRoot[id] ?? [])
                .filter { $0.count <= folders.count && Array(folders.prefix($0.count)) == $0 }
                .max { $0.count < $1.count }
            planned.append(
                PlannedFile(
                    file: file,
                    folderID: id,
                    project: project,
                    isLeftOut: LeftOut.covers(leftOut, folderID: id, path: file.components)
                )
            )
        }
        files = planned
        nodes = roots.map { root in
            let projects = Set(projectsOfRoot[root.id] ?? [])
            let items = planned.filter { $0.folderID == root.id }.map { (rest: $0.file.components, file: $0) }
            let children = BackupPlan.children(
                of: items,
                path: [],
                folderID: root.id,
                projects: projects,
                leftOut: leftOut,
                locked: LeftOut.covers(leftOut, folderID: root.id, path: [])
            )
            return BackupPlan.folderNode(
                name: root.url.lastPathComponent,
                path: [],
                kind: .watchedFolder,
                folderID: root.id,
                children: children,
                leftOut: leftOut,
                lockedByParent: false
            )
        }
    }

    /// The files a snapshot takes: everything not left out.
    public var included: [PlannedFile] {
        files.filter { !$0.isLeftOut }
    }

    /// How many files the user left out.
    public var leftOutCount: Int {
        files.filter(\.isLeftOut).count
    }

    /// How many projects the files a snapshot takes come from.
    public var projectCount: Int {
        BackupPlan.projectCount(of: included)
    }

    /// How many projects `files` come from.
    public static func projectCount(of files: [PlannedFile]) -> Int {
        Set(files.compactMap { file in file.project.map { ProjectKey(folderID: file.folderID, path: $0) } }).count
    }

    /// A project, told apart from one of the same path in another watched folder.
    private struct ProjectKey: Hashable {
        let folderID: PickedFolder.ID
        let path: [String]
    }

    private typealias Item = (rest: [String], file: PlannedFile)

    private static func children(
        of items: [Item],
        path: [String],
        folderID: PickedFolder.ID,
        projects: Set<[String]>,
        leftOut: [LeftOut],
        locked: Bool
    ) -> [PlanNode] {
        var inFolder: [String: [Item]] = [:]
        var fileNodes: [PlanNode] = []
        for item in items {
            guard let first = item.rest.first else {
                continue
            }
            if item.rest.count == 1 {
                let filePath = path + [first]
                let itself = leftOut.contains(LeftOut(folderID: folderID, path: filePath))
                fileNodes.append(
                    PlanNode(
                        id: nodeID(folderID: folderID, path: filePath),
                        folderID: folderID,
                        path: filePath,
                        name: first,
                        kind: .file,
                        children: [],
                        files: 1,
                        leftOutFiles: item.file.isLeftOut ? 1 : 0,
                        isLeftOutItself: itself,
                        isLockedByParent: locked
                    )
                )
            } else {
                inFolder[first, default: []].append((rest: Array(item.rest.dropFirst()), file: item.file))
            }
        }
        let folderNodes = inFolder.keys.sorted(by: BackupPlan.finderOrder).map { name -> PlanNode in
            let folderPath = path + [name]
            let itself = leftOut.contains(LeftOut(folderID: folderID, path: folderPath))
            let nested = BackupPlan.children(
                of: inFolder[name, default: []],
                path: folderPath,
                folderID: folderID,
                projects: projects,
                leftOut: leftOut,
                locked: locked || itself
            )
            return BackupPlan.folderNode(
                name: name,
                path: folderPath,
                kind: projects.contains(folderPath) ? .project : .folder,
                folderID: folderID,
                children: nested,
                leftOut: leftOut,
                lockedByParent: locked
            )
        }
        return folderNodes + fileNodes.sorted { BackupPlan.finderOrder($0.name, $1.name) }
    }

    private static func folderNode(
        name: String,
        path: [String],
        kind: PlanNode.Kind,
        folderID: PickedFolder.ID,
        children: [PlanNode],
        leftOut: [LeftOut],
        lockedByParent: Bool
    ) -> PlanNode {
        PlanNode(
            id: nodeID(folderID: folderID, path: path),
            folderID: folderID,
            path: path,
            name: name,
            kind: kind,
            children: children,
            files: children.reduce(0) { $0 + $1.files },
            leftOutFiles: children.reduce(0) { $0 + $1.leftOutFiles },
            isLeftOutItself: leftOut.contains(LeftOut(folderID: folderID, path: path)),
            isLockedByParent: lockedByParent
        )
    }

    private static func nodeID(folderID: PickedFolder.ID, path: [String]) -> String {
        ([folderID.uuidString] + path).joined(separator: "/")
    }

    /// The order Finder lists names in: numbers by their value, upper and lower case alike.
    private static func finderOrder(_ first: String, _ second: String) -> Bool {
        first.localizedStandardCompare(second) == .orderedAscending
    }
}
