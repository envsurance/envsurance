// apps/macos/App/History/HistoryBook.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The history of one file as an open book: a version on the left, the one after it on the right, with the lines that
/// changed marked, and pages that turn to older and newer ones. With Reduce Motion the pages fade instead.
struct HistoryBook: View {
    @Bindable var history: HistoryModel
    let file: FileHistory
    /// Takes a version into a restore.
    let restore: (FileVersion) -> Void
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// Which way a page is turning right now: 1 to the newer pages, -1 to the older ones.
    @State private var turning: Int?
    /// Whether the arrow keys reach the book: from the first click in it, or the first page turned, on.
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: file.fileName)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: Home.display(file.location(home: Home.url).path(percentEncoded: false)))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            GeometryReader { space in
                book(half: space.size.width / 2, height: space.size.height)
            }
            .focusable()
            .focused($isFocused)
            .simultaneousGesture(TapGesture().onEnded { _ in isFocused = true })
            .onKeyPress(.leftArrow) {
                turn(-1)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                turn(1)
                return .handled
            }
            controls
        }
        .padding(24)
    }

    // MARK: Pages

    /// The open pages, and over them the one that is turning. While a page turns, the page it uncovers is there
    /// already, and the page it will cover stays until it lands.
    private func book(half: CGFloat, height: CGFloat) -> some View {
        let open = history.page
        let left = turning == -1 ? open - 1 : open
        let right = turning == 1 ? open + 1 : open
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                // Each page is a view of its own, so one that is opened starts at its first line.
                page(.before, of: left)
                    .id("before \(left)")
                    .transition(.opacity)
                    .frame(width: half, height: height)
                page(.after, of: right)
                    .id("after \(right)")
                    .transition(.opacity)
                    .frame(width: half, height: height)
            }
            if let turning {
                TurningPage(
                    isForward: turning == 1,
                    front: page(.after, of: turning == 1 ? open : open - 1, isTurning: true),
                    back: page(.before, of: turning == 1 ? open + 1 : open, isTurning: true),
                    landed: land
                )
                .frame(width: half, height: height)
                .offset(x: half)
                .accessibilityHidden(true)
            }
        }
    }

    /// One side of the pages at `place`: the version that is there, or what a file with a single version shows.
    @ViewBuilder
    private func page(_ side: HistoryPage.Side, of place: Int, isTurning: Bool = false) -> some View {
        if place >= 0, place + 1 < file.versions.count {
            let changes = history.changes(after: place, in: file)
            let version = file.versions[side == .before ? place : place + 1]
            HistoryPage(
                side: side,
                version: version,
                changed: side == .before ? changes.removed : changes.added,
                showsValues: history.showsValues,
                restore: isTurning ? nil : { restore(version) }
            )
        } else if side == .after, let only = file.versions.last {
            HistoryPage(
                side: side,
                version: only,
                changed: [],
                showsValues: history.showsValues,
                restore: { restore(only) }
            )
        } else {
            HistoryBlankPage()
        }
    }

    // MARK: Turning

    /// Turns a page, unless one is in the air or there is none that way.
    private func turn(_ step: Int) {
        guard turning == nil, history.hasPage(step) else {
            return
        }
        isFocused = true
        if reducesMotion {
            withAnimation(.easeInOut(duration: 0.2)) {
                history.turn(step, in: file.id)
            }
        } else {
            turning = step
        }
    }

    /// The page in the air has landed: it is one of the open pages now.
    private func land() {
        guard let step = turning else {
            return
        }
        history.turn(step, in: file.id)
        turning = nil
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button {
                turn(-1)
            } label: {
                Label("Older", systemImage: "chevron.left")
            }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(!history.hasPage(-1))
            Button {
                turn(1)
            } label: {
                Label("Newer", systemImage: "chevron.right")
            }
            .keyboardShortcut("]", modifiers: .command)
            .disabled(!history.hasPage(1))
            Text(position)
                .foregroundStyle(.secondary)
            Spacer()
            Toggle("Show Values", isOn: $history.showsValues)
                .toggleStyle(.button)
                .tint(history.showsValues ? Theme.fill : Theme.brand)
        }
    }

    /// Which change is open.
    private var position: LocalizedStringResource {
        file.changes == 0 ? "Not changed since it was first backed up" : "Change \(history.page + 1) of \(file.changes)"
    }
}
