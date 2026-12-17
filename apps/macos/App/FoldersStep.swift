// apps/macos/App/FoldersStep.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Step 2: the folders to look in, picked in the open panel or dropped on the window.
struct FoldersStep: View {
    @Bindable var editor: PlanEditor
    @State private var isTargeted = false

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
                        editor.remove(folder)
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
                    Add the one folder that holds all your repos, not each repo. New projects you clone into it \
                    are picked up on the next backup.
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
    }

    private var dropZone: some View {
        HStack(spacing: 8) {
            Text("Drag a folder here, or")
                .foregroundStyle(.secondary)
            Button("Add Folder…") {
                editor.add(Panels.chooseFolders())
            }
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
