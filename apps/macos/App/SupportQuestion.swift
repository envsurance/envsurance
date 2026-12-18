// apps/macos/App/SupportQuestion.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Asked after a restore that brought files back, at most once a month: support Envsurance, or say what went
/// wrong. The app sends nothing either way; both open a page in the browser.
struct SupportQuestion: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var isHidden = false

    var body: some View {
        if !isHidden {
            VStack(alignment: .leading, spacing: 12) {
                Text("Did Envsurance get your files back?")
                    .font(.headline)
                Text("""
                    Envsurance is free and open source. If you or your company rely on it, support it so it stays \
                    that way. If something went wrong, tell us on GitHub so the next restore goes better.
                    """)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    Button("Support Envsurance") {
                        openURL(Links.support)
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Report a Problem") {
                        openURL(Links.newIssue)
                    }
                    Spacer()
                    Button("Don't Ask Again") {
                        model.neverAskForSupport()
                        isHidden = true
                    }
                    .buttonStyle(.link)
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.brand.opacity(0.08)))
        }
    }
}
