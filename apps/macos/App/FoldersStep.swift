// apps/macos/App/FoldersStep.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Step 2: the folders to look in, picked in the open panel or dropped on the window. Removing one asks first.
struct FoldersStep: View {
    @Bindable var editor: PlanEditor
    @State private var isTargeted = false
    /// The folder the user is asked about before it goes.
    @State private var removing: PickedFolder?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeading(
                title: "Where do your projects live?",
                detail: "Add the folders that hold your repos. Envsurance only looks inside the folders you add."
            )
            VStack(spacing: 0) {
                ForEach(editor.folders) { folder in
                    FolderRow(
                        folder: folder,
                        projects: editor.projectCount(in: folder),
                        isScanning: editor.isScanning
                    ) {
                        removing = folder
                    }
                    Divider()
                }
                dropZone
            }
            .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.secondary.opacity(0.3)))
            if let problem = editor.problem {
                ProblemText(problem)
            }
            Label {
                Text("""
                    Add the one folder that holds all your repos, not each repo. When a new project appears in it, \
                    Envsurance asks whether to back it up.
                    """)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "lightbulb")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(32)
        .alert(
            "Remove this folder?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { folder in
            Button("Remove", role: .destructive) {
                editor.remove(folder)
            }
            Button("Cancel", role: .cancel) {}
        } message: { folder in
            Text("""
                Envsurance stops backing up what is in \(Home.display(folder.path)), and forgets what you left out of \
                it. The folder and its files stay on your Mac, and the backups you have keep what they hold.
                """)
        }
    }

    private var dropZone: some View {
        HStack(spacing: 8) {
            Text("Drag a folder here, or")
                .foregroundStyle(.secondary)
            Button("Add Folder…") {
                editor.add(Panels.chooseFolders())
            }
            .mainButton()
            // Until a folder is added, adding one is the step's one action, so it is as large as Continue.
            .controlSize(editor.folders.isEmpty ? .large : .regular)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(isTargeted ? Theme.brand.opacity(0.08) : Color.clear)
        .dropDestination(for: URL.self) { urls, _ in
            let folders = urls.filter { url in
                // A dropped item whose kind cannot be read is not a folder Envsurance can use.
                (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            }
            editor.add(folders)
            return !folders.isEmpty
        } isTargeted: { targeted in
            isTargeted = targeted
        }
    }
}
