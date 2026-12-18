// apps/macos/App/SnapshotList.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Every backup in the backup folder, newest first, one section per Mac with this Mac first.
struct SnapshotList: View {
    @Environment(AppModel.self) private var model
    @Bindable var restore: RestoreModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let problem = restore.listProblem {
                ProblemText(problem)
                    .padding(16)
            } else if restore.snapshots.isEmpty {
                Text("No backups in this folder yet.")
                    .foregroundStyle(.secondary)
                    .padding(16)
            }
            List(selection: $restore.selectedID) {
                ForEach(macs, id: \.self) { mac in
                    Section {
                        ForEach(restore.snapshots.filter { $0.mac == mac }) { snapshot in
                            SnapshotRow(snapshot: snapshot, record: mac == thisMac ? records[snapshot.fileName] : nil)
                        }
                    } header: {
                        if mac == thisMac {
                            Text("This Mac: \(mac)")
                        } else {
                            Text(verbatim: mac)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .onChange(of: restore.selectedID) {
                restore.choiceChanged()
            }
        }
    }

    private var thisMac: String? {
        restore.places?.macFolderName
    }

    /// The Macs with backups here, this Mac first, then the others by name.
    private var macs: [String] {
        let all = Set(restore.snapshots.map(\.mac))
        let others = all.subtracting([thisMac].compactMap { $0 }).sorted()
        guard let thisMac, all.contains(thisMac) else {
            return others
        }
        return [thisMac] + others
    }

    /// What this Mac remembers of its snapshots, by file name: how many files each holds, and which a restore
    /// saved.
    private var records: [String: BackupRecord] {
        Dictionary(model.settings.history.map { ($0.fileName, $0) }, uniquingKeysWith: { _, newer in newer })
    }
}
