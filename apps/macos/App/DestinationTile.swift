// apps/macos/App/DestinationTile.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// One choice under Where: a cloud service, or any other folder.
struct DestinationTile: View {
    let service: CloudService
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 24))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.callout)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 84)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isChosen ? Theme.brand.opacity(0.12) : Color.secondary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isChosen ? Theme.brand : Color.secondary.opacity(0.25), lineWidth: isChosen ? 2 : 1)
        )
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var title: LocalizedStringResource {
        switch service {
        case .googleDrive:
            return "Google Drive"
        case .iCloudDrive:
            return "iCloud Drive"
        case .dropbox:
            return "Dropbox"
        case .oneDrive:
            return "OneDrive"
        case .other:
            return "Other folder…"
        }
    }

    private var symbol: String {
        switch service {
        case .googleDrive:
            return "externaldrive.badge.icloud"
        case .iCloudDrive:
            return "icloud"
        case .dropbox:
            return "archivebox"
        case .oneDrive:
            return "cloud"
        case .other:
            return "folder"
        }
    }
}
