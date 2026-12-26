// apps/macos/App/RestoreDone.swift (envsurance)
import AppKit
import EnvsuranceCore
import SwiftUI

/// The end of a restore: what it did, whether it brought back the right files, how to undo it, and, after a restore
/// that brought files back, at most once a month, whether Envsurance was worth supporting.
struct RestoreDone: View {
    @Environment(AppModel.self) private var model
    @Bindable var restore: RestoreModel
    let outcome: RestoreModel.Outcome

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.brand)
                .accessibilityHidden(true)
            switch outcome {
            case .putBack(let files, let savedFirst, let check):
                Text("^[\(files) file](inflect: true) back in place")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                if let check {
                    question(check)
                }
                if savedFirst {
                    Text("""
                        The versions they replaced are also saved, encrypted, as a backup marked Before a restore, at \
                        the top of the list. Restore it any time to undo this.
                        """)
                        .foregroundStyle(check == nil ? .primary : .secondary)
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
            if restore.asksForSupport, isRight {
                SupportQuestion()
            }
            Spacer()
            HStack {
                Spacer()
                Button(waits ? "Decide Later" : "Done") {
                    restore.startOver()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(32)
    }

    /// The question about this restore, when there is one.
    private var checkID: RestoreCheck.ID? {
        if case .putBack(_, _, let check) = outcome {
            return check
        }
        return nil
    }

    /// Whether that question still waits for an answer.
    private var waits: Bool {
        checkID.map { model.checks.check($0) != nil } ?? false
    }

    /// Whether nothing speaks against the restore: there was no question about it, or the user said it is right.
    private var isRight: Bool {
        checkID.map { model.checks.answers[$0] == .kept } ?? true
    }

    /// The question whether the restore is right, or, once it is answered, what the answer did.
    @ViewBuilder
    private func question(_ id: RestoreCheck.ID) -> some View {
        if let check = model.checks.check(id), let places = restore.placesWithKey {
            RestoreCheckCard(check: check, places: places) {
                restore.reload()
            }
        } else if let answer = model.checks.answers[id] {
            Label {
                Text(answer == .kept ? "The stashed copies are deleted." : "The old files are back as they were.")
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.brand)
            }
        }
    }
}
