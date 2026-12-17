// apps/macos/App/AllSetStep.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Step 7: the first snapshot is saved, then the window closes and Envsurance works from the menu bar.
struct AllSetStep: View {
    @Environment(AppModel.self) private var model
    @Bindable var setup: SetupModel
    let finish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 52))
                .foregroundStyle(Theme.brand)
                .accessibilityHidden(true)
            switch setup.firstBackup {
            case .notStarted, .running:
                Text("Saving your first backup…")
                    .font(.system(size: 28, weight: .bold))
                ProgressView()
                    .controlSize(.small)
            case .saved(let files, let projects):
                Text("You're covered.")
                    .font(.system(size: 34, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text("""
                    Your first backup is saved: ^[\(files) file](inflect: true) \
                    from ^[\(projects) project](inflect: true).
                    """)
                    .font(.title3)
                Text("""
                    From now on Envsurance backs up \(ScheduleText.phrase(model.settings.schedule)) \
                    and keeps a dated history.
                    """)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Label {
                    Text("""
                        After setup, this window closes and Envsurance keeps working from the shield \
                        in the menu bar.
                        """)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "menubar.arrow.up.rectangle")
                }
                .foregroundStyle(.secondary)
                StartupSwitches()
            case .failed(let reason):
                Text("Your first backup didn't save")
                    .font(.system(size: 28, weight: .bold))
                ProblemText(reason)
                Button("Try Again") {
                    Task {
                        await setup.runFirstBackup(model: model)
                    }
                }
            }
            Spacer()
            HStack {
                Spacer()
                Button("Finish", action: finish)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!setup.firstBackupSaved)
            }
        }
        .padding(48)
        .task {
            await setup.runFirstBackup(model: model)
        }
    }
}
