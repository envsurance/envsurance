// apps/macos/App/WelcomeStep.swift (envsurance)
import SwiftUI

/// Step 1: what Envsurance does, and its three promises.
struct WelcomeStep: View {
    let start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 52))
                .foregroundStyle(Theme.brand)
                .accessibilityHidden(true)
            Text("Save the envs.")
                .font(.system(size: 34, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text("""
                Envsurance backs up your .env files and keys on a schedule, encrypted, and keeps a dated history \
                you can restore from. Lose your Mac and they're still safe.
                """)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 16) {
                WelcomeRow(
                    symbol: "lock.shield",
                    title: "Post quantum encryption",
                    detail: "ML-KEM-768 with X25519. Only your key can open a backup, and you keep the only copy."
                )
                WelcomeRow(
                    symbol: "wifi.slash",
                    title: "No internet access",
                    detail: """
                        The app can't connect to anything. It writes encrypted files to a folder, \
                        and your cloud app syncs them.
                        """
                )
                WelcomeRow(
                    symbol: "chevron.left.forwardslash.chevron.right",
                    title: "Free and open source",
                    detail: "No account, no tracking. Every line of code is public on GitHub."
                )
            }
            Spacer()
            Button("Get Started", action: start)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(48)
    }
}
