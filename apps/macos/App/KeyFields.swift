// apps/macos/App/KeyFields.swift (envsurance)
import AuthenticationServices
import SwiftUI

/// The field for the user's key, the buttons that use the key or a passkey, how far the opening is, and what went
/// wrong. The screen that opens one backup and the one that opens them all both show it.
struct KeyFields<Status: View>: View {
    @Bindable var prompt: KeyPrompt
    /// What the main button says.
    let title: LocalizedStringKey
    /// Whether something is being opened with the key right now.
    let isOpening: Bool
    /// Opens with the key in the field.
    let open: () -> Void
    /// Opens with a passkey, through macOS's sheet.
    let openWithPasskey: (AuthorizationController) -> Void
    /// What shows beside the buttons while it opens.
    @ViewBuilder let status: Status
    @Environment(\.authorizationController) private var authorizationController

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                SecureField("AGE-SECRET-KEY-PQ-1…", text: $prompt.text)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel(Text("Your key"))
                    .onSubmit(open)
                Button("Paste") {
                    prompt.paste()
                }
            }
            HStack(spacing: 12) {
                Button(title, action: open)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(prompt.text.isEmpty || isOpening)
                if prompt.offersPasskeys {
                    Button("Use a Passkey") {
                        openWithPasskey(authorizationController)
                    }
                    .controlSize(.large)
                    .disabled(isOpening)
                }
                if isOpening {
                    status
                }
            }
            if let problem = prompt.problem {
                ProblemText(problem)
            }
        }
    }
}
