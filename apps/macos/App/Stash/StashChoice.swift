// apps/macos/App/Stash/StashChoice.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Whether a restore stashes the files it replaces, and where: next to each file, or in a folder the user picks or
/// makes. The choice is kept for the next restore.
struct StashChoice: View {
    @Environment(AppModel.self) private var model
    @State private var problem: LocalizedStringResource?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Toggle(
                    "Stash the files it replaces",
                    isOn: Binding(
                        get: { model.settings.stashesReplacedFiles },
                        set: { on in model.update { $0.stashesReplacedFiles = on } }
                    )
                )
                .toggleStyle(.checkbox)
                Menu {
                    Button("Next to Each File") {
                        model.update { $0.stashFolder = nil }
                    }
                    Button("Choose a Folder…") {
                        chooseFolder()
                    }
                } label: {
                    if let folder = model.settings.stashFolder {
                        Text("In \(folder.name)")
                    } else {
                        Text("Next to each file")
                    }
                }
                .fixedSize()
                .disabled(!model.settings.stashesReplacedFiles)
                .accessibilityLabel(Text("Where stashed files go"))
            }
            if model.settings.stashesReplacedFiles {
                Text("""
                    Each replaced file stays as a copy, such as .env.stashed, until you say the restore is right. The \
                    copy isn't encrypted. Envsurance never backs it up, and tells Git to ignore it.
                    """)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let problem {
                ProblemText(problem)
            }
        }
    }

    /// Asks for the folder, warning when it syncs to a cloud, and keeps access to it.
    private func chooseFolder() {
        problem = nil
        while let url = Panels.chooseStashFolder() {
            if SyncedFolder.isSynced(url, home: Home.url), !Panels.confirmSyncedStash() {
                continue
            }
            do {
                let folder = try FolderAccess.bookmark(for: url)
                model.update { $0.stashFolder = folder }
            } catch {
                problem = ErrorText.of(error)
            }
            return
        }
    }
}
