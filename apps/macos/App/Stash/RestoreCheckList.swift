// apps/macos/App/Stash/RestoreCheckList.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The restores that wait for the user's answer, at the top of Backups: the newest one, and how many more there are.
/// One at a time, so the backups below keep their room; the menu lists them all.
struct RestoreCheckList: View {
    @Environment(AppModel.self) private var model
    /// The checks to show, newest first.
    let checks: [RestoreCheck]
    let places: RestoreModel.Places
    /// Runs once an answer is carried out.
    let answered: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let newest = checks.first {
                RestoreCheckCard(check: newest, places: places, answered: answered)
            }
            if checks.count > 1 {
                Text("Then ^[\(checks.count - 1) more restore](inflect: true) to check. The menu lists them all.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
    }
}
