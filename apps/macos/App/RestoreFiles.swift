// apps/macos/App/RestoreFiles.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The files of an opened backup, each compared with this Mac, and the two ways to restore the ticked ones: put
/// them back in place, or copy them into a new folder.
struct RestoreFiles: View {
    @Environment(AppModel.self) private var model
    @Bindable var restore: RestoreModel
    let opened: RestoreModel.Opened
    /// Asks for the folders files may go back into, during setup's restore.
    let allowFolders: (() -> Void)?
    @State private var isConfirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StepHeading(
                title: "Choose what to restore",
                detail: """
                    The files that changed or are missing on this Mac are ticked. Put Back replaces the files on \
                    this Mac with these versions. Restore to a New Folder copies them into a folder you choose and \
                    changes nothing on this Mac.
                    """
            )
            HStack(spacing: 14) {
                Button("Select All") {
                    restore.tickAll()
                }
                .buttonStyle(.link)
                Button("Select None") {
                    restore.tickNone()
                }
                .buttonStyle(.link)
                Spacer()
                Text("\(restore.ticked.count) of ^[\(opened.items.count) file](inflect: true) ticked")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            List(opened.items) { item in
                RestoreFileRow(
                    item: item,
                    isTicked: Binding(get: { restore.isTicked(item) }, set: { restore.setTicked(item, $0) })
                )
            }
            .listStyle(.bordered)
            if RestoreItem.needsFolders(for: opened.items, ticked: restore.ticked, canAllow: allowFolders != nil) {
                outsideNote
            }
            if opened.items.contains(where: { $0.state == .changed }) {
                StashChoice()
            }
            if let problem = restore.problem {
                ProblemText(problem)
            }
            HStack(spacing: 12) {
                if restore.stage == .working {
                    ProgressView()
                        .controlSize(.small)
                    Text("Restoring…")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Restore to a New Folder…") {
                    chooseNewFolder()
                }
                .disabled(restore.tickedItems.isEmpty || restore.stage == .working)
                Button {
                    isConfirming = true
                } label: {
                    Text("Put Back ^[\(restore.puttableItems.count) File](inflect: true)…")
                }
                .buttonStyle(.borderedProminent)
                .disabled(restore.puttableItems.isEmpty || restore.stage == .working)
            }
            .controlSize(.large)
        }
        .padding(24)
        .confirmationDialog(confirmTitle, isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Put Back", role: restore.putBackCounts.replaced > 0 ? .destructive : nil) {
                Task {
                    await restore.putBack()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            confirmMessage
        }
    }

    /// How many ticked files Envsurance may not write in place.
    private var outsideCount: Int {
        restore.tickedItems.count - restore.puttableItems.count
    }

    @ViewBuilder
    private var outsideNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            if allowFolders == nil {
                Text("""
                    Outside the folders Envsurance watches: ^[\(outsideCount) ticked file](inflect: true). Those \
                    can only go to a new folder. Add their folder under Folders in Settings to put them back.
                    """)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("""
                    Envsurance can only put files back into folders you allow. Allow the folders that hold your \
                    projects, such as Developer, and Envsurance watches them from then on.
                    """)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if let allowFolders {
                Button("Allow Folders…", action: allowFolders)
            }
        }
        .font(.callout)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }

    private var confirmTitle: Text {
        restore.putBackCounts.replaced > 0 ? Text("Replace files on this Mac?") : Text("Put back missing files?")
    }

    private var confirmMessage: Text {
        let counts = restore.putBackCounts
        let date = opened.snapshot.date
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day().hour().minute()
        if counts.replaced == 0 {
            return Text("""
                This puts back ^[\(counts.missing) missing file](inflect: true), as they were on \
                \(date, format: style). Nothing on this Mac is replaced.
                """)
        }
        if counts.missing == 0 {
            return Text("""
                This replaces ^[\(counts.replaced) file](inflect: true) on this Mac with \(versions) from \
                \(date, format: style). \(savedFirst)
                """)
        }
        return Text("""
            This replaces ^[\(counts.replaced) file](inflect: true) on this Mac with \(versions) from \
            \(date, format: style), and puts back ^[\(counts.missing) missing file](inflect: true). \(savedFirst)
            """)
    }

    /// What a restore puts in place of the files it replaces, in words that agree with how many they are.
    private var versions: Text {
        restore.putBackCounts.replaced == 1 ? Text("its version") : Text("their versions")
    }

    /// What happens to the files that are replaced, before they are.
    private var savedFirst: Text {
        if model.stashesReplacedFiles {
            return Text("""
                Envsurance backs up the current versions first, stashes a copy of each, and asks you afterwards \
                whether the restore is right.
                """)
        }
        return Text("Envsurance backs up the current versions first, so you can undo this from Backups.")
    }

    /// Asks where the new folder goes, warning when that place syncs to a cloud, then copies the files there.
    private func chooseNewFolder() {
        while let parent = Panels.chooseRestoreFolder() {
            if SyncedFolder.isSynced(parent, home: Home.url), !Panels.confirmSyncedRestore() {
                continue
            }
            restore.copy(into: parent)
            return
        }
    }
}
