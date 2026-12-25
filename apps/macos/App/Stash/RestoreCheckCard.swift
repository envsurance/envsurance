// apps/macos/App/Stash/RestoreCheckCard.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Asks whether a restore brought back the files the user wanted: yes deletes the stashed copies of what it
/// replaced, no puts the old files back. The restore's last screen and the top of Backups show it.
struct RestoreCheckCard: View {
    @Environment(AppModel.self) private var model
    let check: RestoreCheck
    let places: RestoreModel.Places
    /// Runs once an answer is carried out, as the list of backups may have a new one.
    let answered: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isOne ? "Is this the version you wanted?" : "Are these the versions you wanted?")
                .font(.headline)
            Text(detail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(isOne ? "Yes, Delete the Copy" : "Yes, Delete the Copies") {
                    Task {
                        await model.checks.keepRestored(check, places: places)
                        answered()
                    }
                }
                Button(isOne ? "No, Put the Old File Back" : "No, Put the Old Files Back") {
                    Task {
                        await model.checks.putOldBack(check, places: places)
                        answered()
                    }
                }
                Button("Show in Finder") {
                    Task {
                        await model.checks.show(check, places: places)
                    }
                }
                .buttonStyle(.link)
                if isWorking {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .disabled(isWorking)
            if model.checks.seenByGit.contains(check.id) {
                ProblemText("""
                    Git can list the stashed copies here, since Envsurance couldn't change the project's own list of \
                    files to ignore. Don't commit them.
                    """)
            }
            if let problem = model.checks.problems[check.id] {
                ProblemText(problem)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.brand.opacity(0.08)))
    }

    private var isOne: Bool {
        check.copies.count == 1
    }

    private var isWorking: Bool {
        model.checks.working.contains(check.id)
    }

    /// When the restore ran, from which backup, and where the copies are.
    private var detail: LocalizedStringResource {
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day().hour().minute()
        let restored = check.restored.formatted(style)
        let backup = check.backup.formatted(style)
        if let folder = check.folder {
            return """
                Restored \(restored) from the backup of \(backup). What it replaced is stashed in \
                \(Home.display(folder.picked.path)), so you can run your project before you decide. The copies \
                aren't encrypted.
                """
        }
        return """
            Restored \(restored) from the backup of \(backup). What it replaced is stashed next to it, with .stashed \
            after the name, so you can run your project before you decide. The copies aren't encrypted.
            """
    }
}
