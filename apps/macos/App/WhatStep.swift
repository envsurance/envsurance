// apps/macos/App/WhatStep.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Step 3: the groups of files to back up, each with how many it finds, and the user's own patterns.
struct WhatStep: View {
    @Bindable var editor: PlanEditor
    @State private var draft = ""
    @State private var draftNote: LocalizedStringResource?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StepHeading(
                    title: "What should Envsurance back up?",
                    detail: """
                        We ticked the kinds of files we found in your folders. Untick any you don't need, \
                        and add anything we missed.
                        """
                )
                Text("Common files")
                    .font(.headline)
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Presets.all) { preset in
                        PresetCard(
                            preset: preset,
                            count: editor.count(of: preset),
                            isTicked: Binding(
                                get: { editor.isTicked(preset) },
                                set: { ticked in editor.setTicked(preset, ticked) }
                            )
                        )
                    }
                }
                Text("Your own files")
                    .font(.headline)
                HStack {
                    TextField("A file name or pattern, like config.local.json or *.secret", text: $draft)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(add)
                    Button("Add", action: add)
                        .mainButton()
                        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let draftNote {
                    ProblemText(draftNote)
                }
                if !editor.selection.patterns.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), alignment: .leading)], alignment: .leading) {
                        ForEach(editor.selection.patterns, id: \.self) { pattern in
                            PatternChip(pattern: pattern, count: editor.count(ofPattern: pattern)) {
                                editor.removePattern(pattern)
                            }
                        }
                    }
                }
                Text("""
                    Use * to match anything. End a name with / to save everything in folders with that name, \
                    like secrets/.
                    """)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(32)
        }
    }

    private func add() {
        let typed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else {
            return
        }
        if editor.addPattern(typed) {
            draft = ""
            draftNote = nil
        } else if editor.selection.patterns.contains(typed) {
            draftNote = "That pattern is in the list already."
        } else {
            draftNote = "Patterns here are backed up. To leave something out, use the next step."
        }
    }
}
