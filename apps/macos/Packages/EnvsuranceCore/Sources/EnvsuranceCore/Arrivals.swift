// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Arrivals.swift (envsurance)

/// What a check found that is new since the checks before it, and what it backs up.
public struct Arrivals: Sendable, Hashable {
    /// Files backed up for the first time, in groups Envsurance already backs up.
    public var newFiles: [ArrivedFile]
    /// Groups found for the first time: their files wait, out of every backup, until the user decides.
    public var waiting: [WaitingGroup]
    /// The keys of the files this check backs up. The settings remember them as known.
    public var fileKeys: Set<String>
    /// The keys of the groups this check takes as known without asking: every group at the first check, when
    /// nothing is known yet, and every group of a watched folder the user just added, whose tree they saw when
    /// they added it. Any other group becomes known only when the user decides on it.
    public var groupKeys: Set<String>

    /// Arrivals with these parts; nothing by default.
    public init(
        newFiles: [ArrivedFile] = [],
        waiting: [WaitingGroup] = [],
        fileKeys: Set<String> = [],
        groupKeys: Set<String> = []
    ) {
        self.newFiles = newFiles
        self.waiting = waiting
        self.fileKeys = fileKeys
        self.groupKeys = groupKeys
    }

    /// Sorts the files a plan includes. Files in known groups are backed up, and the ones not known before are
    /// new. Files in groups never seen wait, in the order the groups were found. With no known groups, at the
    /// first check, everything is backed up and becomes known, and nothing is new; the same goes for the groups
    /// of a watched folder that is not in `knownFolders`.
    ///
    /// - Parameter knownFolders: the watched folders the checks before this one went through.
    /// - Parameter rootNames: each watched folder's name, for a waiting group that is the folder itself.
    public static func sort(
        _ included: [PlannedFile],
        knownFiles: Set<String>?,
        knownGroups: Set<String>?,
        knownFolders: Set<PickedFolder.ID>?,
        rootNames: [PickedFolder.ID: String]
    ) -> (backUp: [PlannedFile], arrivals: Arrivals) {
        guard let knownGroups else {
            let fileKeys = Set(included.map(FileGroup.key(of:)))
            let groupKeys = Set(included.map { FileGroup(of: $0).key })
            return (included, Arrivals(fileKeys: fileKeys, groupKeys: groupKeys))
        }
        let known = knownFiles ?? []
        let folders = knownFolders ?? []
        var backUp: [PlannedFile] = []
        var newFiles: [ArrivedFile] = []
        var takenAsKnown = Set<String>()
        var waitingOrder: [FileGroup] = []
        var waitingFiles: [FileGroup: [String]] = [:]
        var waitingPaths: [FileGroup: [[String]]] = [:]
        for file in included {
            let group = FileGroup(of: file)
            let key = FileGroup.key(of: file)
            if !folders.contains(file.folderID) {
                backUp.append(file)
                takenAsKnown.insert(group.key)
            } else if knownGroups.contains(group.key) {
                backUp.append(file)
                if !known.contains(key) {
                    newFiles.append(ArrivedFile(path: file.file.components.joined(separator: "/"), key: key))
                }
            } else {
                if waitingFiles[group] == nil {
                    waitingOrder.append(group)
                }
                waitingFiles[group, default: []].append(key)
                waitingPaths[group, default: []].append(file.file.components)
            }
        }
        let waiting = waitingOrder.map { group in
            WaitingGroup(
                group: group,
                name: group.path.last ?? rootNames[group.folderID] ?? "",
                fileKeys: waitingFiles[group] ?? [],
                filePaths: waitingPaths[group] ?? []
            )
        }
        let arrivals = Arrivals(
            newFiles: newFiles,
            waiting: waiting,
            fileKeys: Set(backUp.map(FileGroup.key(of:))),
            groupKeys: takenAsKnown
        )
        return (backUp, arrivals)
    }
}
