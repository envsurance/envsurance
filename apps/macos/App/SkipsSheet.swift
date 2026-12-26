// apps/macos/App/SkipsSheet.swift (envsurance)
import SwiftUI

/// What the user always skips on top of the built-in list, one item per line.
struct SkipsSheet: View {
    @Bindable var editor: PlanEditor
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Always skip")
                .font(.headline)
            Text("""
                Envsurance never backs up node_modules, .git, build output, templates and the copies a restore \
                stashes. Add more here, one per line: a file name or pattern, or a folder name that ends in /.
                """)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $text)
                .font(.body.monospaced())
                .frame(minHeight: 140)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.3)))
            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Save") {
                    editor.setSkips(from: text)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onAppear {
            text = editor.selection.skips.joined(separator: "\n")
        }
    }
}
