// apps/macos/App/WhereWhenStep.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Step 5: the folder snapshots go into, which a cloud app syncs, and when snapshots are taken.
struct WhereWhenStep: View {
    @Bindable var editor: PlanEditor
    @State private var problem: LocalizedStringResource?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StepHeading(
                    title: "Where and when to back up",
                    detail: "Pick a folder your cloud app already syncs, then choose when snapshots are saved."
                )
                Text("Where")
                    .font(.headline)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(CloudService.allCases) { service in
                        DestinationTile(service: service, isChosen: editor.destination?.service == service) {
                            choose(service)
                        }
                    }
                }
                if let destination = editor.destination {
                    Text("""
                        Saves to \(Home.display(destination.folder.path)) › \(Destination.appFolderName) › \
                        \(destination.macFolderName).
                        """)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Pick a tile, then confirm the folder in the window macOS shows.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if let problem {
                    ProblemText(problem)
                }
                Text("When")
                    .font(.headline)
                ScheduleChoices(schedule: $editor.schedule)
                Text("""
                    A snapshot is saved only when something changed. If your Mac is asleep at backup time, \
                    Envsurance catches up when it wakes.
                    """)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(32)
        }
    }

    private func choose(_ service: CloudService) {
        guard let url = Panels.chooseDestination(start: service.startFolder, message: message(for: service)) else {
            return
        }
        do {
            let folder = try FolderAccess.bookmark(for: url)
            let macFolderName = editor.destination?.macFolderName
                ?? Destination.folderName(forMacNamed: MacName.current)
            editor.destination = Destination(service: service, folder: folder, macFolderName: macFolderName)
            problem = nil
        } catch {
            problem = ErrorText.of(error)
        }
    }

    private func message(for service: CloudService) -> String {
        switch service {
        case .googleDrive:
            return String(localized: "Choose your Google Drive folder, such as My Drive.")
        case .iCloudDrive:
            return String(localized: "Choose iCloud Drive, or a folder in it.")
        case .dropbox:
            return String(localized: "Choose your Dropbox folder.")
        case .oneDrive:
            return String(localized: "Choose your OneDrive folder.")
        case .other:
            return String(localized: "Choose the folder backups go into. One that a sync app uploads keeps them safe.")
        }
    }
}
