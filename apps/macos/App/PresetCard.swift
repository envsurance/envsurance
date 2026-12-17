// apps/macos/App/PresetCard.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// One group of files under Common files: ticked or not, its patterns, and how many files it finds.
struct PresetCard: View {
    let preset: Preset
    let count: Int?
    @Binding var isTicked: Bool

    var body: some View {
        Toggle(isOn: $isTicked) {
            VStack(alignment: .leading, spacing: 4) {
                Text(PresetCard.title(of: preset))
                    .fontWeight(.medium)
                Text(verbatim: preset.patterns.joined(separator: "  "))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                found
                    .font(.caption)
                    .foregroundStyle(count == 0 ? Color.secondary : Theme.brand)
            }
        }
        .toggleStyle(.checkbox)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isTicked ? Theme.brand : Color.secondary.opacity(0.3))
        )
    }

    private var found: Text {
        guard let count else {
            return Text("Looking…")
        }
        return count == 0 ? Text("None found") : Text("\(count) found")
    }

    /// The name setup shows for a group.
    static func title(of preset: Preset) -> LocalizedStringResource {
        switch preset.id {
        case "env":
            return ".env files"
        case "secrets":
            return "Local dev secrets"
        case "keys":
            return "Keys and certificates"
        case "registries":
            return "Package registry logins"
        case "cloud":
            return "Cloud and Firebase credentials"
        case "terraform":
            return "Terraform variables"
        default:
            return "\(preset.title)"
        }
    }
}
