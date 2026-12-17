// apps/macos/App/FolderRow.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// One watched folder: its name, where it is, how many projects it holds, and a button to remove it.
struct FolderRow: View {
    let folder: PickedFolder
    let projects: Int?
    let isScanning: Bool
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .foregroundStyle(Theme.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: folder.name)
                    .fontWeight(.medium)
                Text(verbatim: Home.display(folder.path))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let projects {
                Text("^[\(projects) project](inflect: true)")
                    .foregroundStyle(.secondary)
            } else if isScanning {
                ProgressView()
                    .controlSize(.small)
            }
            Button(action: remove) {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text("Remove \(folder.name)"))
            .help(Text("Remove \(folder.name)"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
