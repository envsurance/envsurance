// apps/macos/App/GeneralSettings.swift (envsurance)
import SwiftUI

/// General: how Envsurance starts, and what it tells the user about.
struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeading(
                title: "General",
                detail: "How Envsurance starts, and what it tells you about."
            )
            StartupSwitches()
            if let problem = model.settingsProblem {
                ProblemText(problem)
            }
            Spacer()
        }
        .padding(32)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
