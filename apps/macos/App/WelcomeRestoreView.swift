// apps/macos/App/WelcomeRestoreView.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Setup's restore, for a Mac that had Envsurance before: find the backup folder, open a backup with the key,
/// put its files back into folders the user allows, then go on with setup using the same backup folder and key.
struct WelcomeRestoreView: View {
    @Bindable var setup: SetupModel
    @Bindable var restore: RestoreModel
    @State private var problem: LocalizedStringResource?

    var body: some View {
        VStack(spacing: 0) {
            StepHeading(
                title: "Restore from a backup",
                detail: """
                    Open a backup with your key and put its files back. Then finish setting up this Mac with the \
                    same backup folder and key.
                    """
            )
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            if restore.places == nil {
                chooseFolder
            } else {
                HStack(spacing: 0) {
                    SnapshotList(restore: restore)
                        .frame(width: 270)
                    Divider()
                    RestorePane(restore: restore, allowFolders: { allowFolders() })
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            Divider()
            footer
        }
        .frame(width: 940, height: 640)
        .tint(Theme.brand)
    }

    private var chooseFolder: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Where are your backups?")
                .font(.headline)
            Text("""
                Choose the folder you picked for backups before: the one that holds the Envsurance folder, often in \
                iCloud Drive or Google Drive.
                """)
                .fixedSize(horizontal: false, vertical: true)
            Button("Choose Backup Folder…") {
                chooseBackupFolder()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Spacer()
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button("Cancel") {
                setup.endRestore()
            }
            .keyboardShortcut(.cancelAction)
            if let problem {
                ProblemText(problem)
            }
            Spacer()
            if restore.places != nil {
                Button("Choose Another Folder…") {
                    chooseBackupFolder()
                }
            }
            Button("Continue Setup") {
                setup.continueAfterRestore()
            }
            .buttonStyle(.borderedProminent)
            .disabled(restore.keyRecipient == nil)
            .help(Text("Continue unlocks once a backup is open."))
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    private func chooseBackupFolder() {
        guard let url = Panels.chooseBackupFolder() else {
            return
        }
        guard url.lastPathComponent != Destination.appFolderName else {
            problem = "That's the Envsurance folder itself. Choose the folder it's in."
            return
        }
        do {
            let folder = try FolderAccess.bookmark(for: url)
            let places = RestoreModel.Places(
                backupFolder: folder,
                macFolderName: Destination.folderName(forMacNamed: MacName.current),
                folders: restore.places?.folders ?? [],
                recipient: nil
            )
            restore.load(places: places)
            problem = restore.snapshots.isEmpty && restore.listProblem == nil
                ? "No backups in that folder. Choose the folder that holds the Envsurance folder."
                : nil
        } catch {
            problem = ErrorText.of(error)
        }
    }

    /// Asks for the folders files go back into. They are the folders Envsurance watches once setup is done.
    private func allowFolders() {
        guard let places = restore.places else {
            return
        }
        var folders = places.folders
        for url in Panels.chooseFolders() {
            let path = Home.display(url.path(percentEncoded: false))
            guard !folders.contains(where: { Home.display($0.path) == path }) else {
                continue
            }
            do {
                folders.append(try FolderAccess.bookmark(for: url))
            } catch {
                problem = ErrorText.of(error)
            }
        }
        restore.recompare(with: folders)
    }
}
