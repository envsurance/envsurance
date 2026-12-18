// apps/macos/App/RestoreDone.swift (envsurance)
import AppKit
import SwiftUI

/// The end of a restore: what it did, how to undo it, and, after a restore that brought files back, at most once
/// a month, whether Envsurance was worth supporting.
struct RestoreDone: View {
    @Bindable var restore: RestoreModel
    let outcome: RestoreModel.Outcome

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.brand)
                .accessibilityHidden(true)
            switch outcome {
            case .putBack(let files, let savedFirst):
                Text("^[\(files) file](inflect: true) back in place")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                if savedFirst {
                    Text("""
                        The versions they replaced are saved as a backup marked Before a restore, at the top of the \
                        list. Restore it to undo this.
                        """)
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .copied(let files, let folder):
                Text("^[\(files) file](inflect: true) restored to a new folder")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: Home.display(folder.path(percentEncoded: false)))
                    .textSelection(.enabled)
                Text("Nothing on this Mac was replaced. Delete the folder once you're done comparing.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                }
            }
            if restore.asksForSupport {
                SupportQuestion()
            }
            Spacer()
            HStack {
                Spacer()
                Button("Done") {
                    restore.startOver()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(32)
    }
}
