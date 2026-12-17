// apps/macos/App/GeneralSettings.swift (envsurance)
import SwiftUI

/// The General tab of Settings.
struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeading(title: "General", detail: "How Envsurance starts, and how it tells you a backup failed.")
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
