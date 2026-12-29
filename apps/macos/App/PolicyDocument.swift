// apps/macos/App/PolicyDocument.swift (envsurance)
import SwiftUI

/// The one page policy: the key, where the backups are, and how to open them without the app. It is drawn
/// into a PDF, so it uses fixed colors that print, not the screen's.
struct PolicyDocument: View {
    let identity: String
    /// What Envsurance and passkey apps call the key.
    let name: String
    let macName: String
    let destination: String
    let made: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                BrandMark(size: 30)
                Text("Envsurance policy")
                    .font(.system(size: 26, weight: .semibold))
            }
            Text("""
                This key opens every backup Envsurance saves on \(macName) from the day below until you reset the \
                key. Anyone who has it can open them, and Envsurance never keeps it where it can be read. Keep this \
                page somewhere safe and private, apart from your backups.
                """)
                .font(.system(size: 12))
            // One line, so the key copies out of the PDF whole: the type shrinks until the key fits the page.
            Text(verbatim: identity)
                .font(.system(size: 12, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black, lineWidth: 1))
            VStack(alignment: .leading, spacing: 4) {
                Text("Made on \(made, format: .dateTime.year().month(.wide).day())")
                Text("Called \(name) in Envsurance and in passkey apps")
                Text("Backups go to \(destination)")
            }
            .font(.system(size: 12))
            Text("To open a backup without the app")
                .font(.system(size: 15, weight: .semibold))
            VStack(alignment: .leading, spacing: 8) {
                Text("1. Install age 1.3 or later, for example with Homebrew: brew install age")
                Text("2. Copy your key, then run these lines in Terminal, with the name of the backup you want:")
                Text(verbatim: """
                    mkdir ~/Restored
                    age -d -i <(pbpaste) env-2026-12-17_09-30-00.tar.gz.age | tar -xzf - -C ~/Restored
                    pbcopy < /dev/null
                    """)
                    .font(.system(size: 11, design: .monospaced))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(white: 0.94))
                Text("""
                    3. Your files appear under Restored in your home folder, in their folders. \
                    The last line clears your clipboard.
                    """)
            }
            .font(.system(size: 12))
            Spacer()
            Text("Envsurance, free and open source, made by Niche Nudge. envsurance.com")
                .font(.system(size: 10))
                .foregroundStyle(Color(white: 0.4))
        }
        .padding(54)
        .foregroundStyle(Color.black)
        .background(Color.white)
    }
}
