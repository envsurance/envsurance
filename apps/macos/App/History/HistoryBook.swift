// apps/macos/App/History/HistoryBook.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The history of one file as an open book: a version on the left, the one after it on the right, with the lines that
/// changed marked, and pages that turn to older and newer ones. With Reduce Motion the pages fade instead. A field over
/// the pages finds a variable or a value in them.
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
            HStack(alignment: .bottom, spacing: 16) {
                title
                Spacer(minLength: 0)
                if file.hasLines {
                    HistoryFind(history: history)
                        .frame(width: 270)
                }
            }
            if history.isMissing {
                ContentUnavailableView {
                    Label("Nothing Found", systemImage: "magnifyingglass")
                } description: {
                    Text("No version of this file has it in a name or a value. Pick another file to look there.")
                }
            } else {
                pages
                controls
            }
        }
        .padding(24)
        .onChange(of: history.wanted) {
            // The page in the air belongs to the search from before.
            turning = nil
        }
    }

    private var title: some View {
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
    }

    // MARK: Pages

    /// The book, which takes the arrow keys while it has the focus. macOS's own ring for that doesn't end where the
    /// pages do, so the book draws one around them.
    private var pages: some View {
        GeometryReader { space in
            book(half: space.size.width / 2, height: space.size.height)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Theme.brand, lineWidth: 2)
                .opacity(isFocused ? 1 : 0)
                .allowsHitTesting(false)
        }
        .simultaneousGesture(TapGesture().onEnded { _ in isFocused = true })
        .onKeyPress(.leftArrow) {
            turn(-1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            turn(1)
            return .handled
        }
    }

    /// The open pages, and over them the one that is turning. While a page turns, the page it uncovers is there
    /// already, and the page it will cover stays until it lands.
    private func book(half: CGFloat, height: CGFloat) -> some View {
        let open = history.page
        let next = turning.flatMap { history.neighbor($0) } ?? open
        let left = turning == -1 ? next : open
        let right = turning == 1 ? next : open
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
                    front: page(.after, of: turning == 1 ? open : next, isTurning: true),
                    back: page(.before, of: turning == 1 ? next : open, isTurning: true),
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
                search: history.lineSearch,
                showsValues: history.showsValues,
                restore: isTurning ? nil : { restore(version) }
            )
        } else if side == .after, let only = file.versions.last {
            HistoryPage(
                side: side,
                version: only,
                changed: [],
                search: history.lineSearch,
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
        guard turning == nil, history.neighbor(step) != nil else {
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
            .disabled(history.neighbor(-1) == nil)
            Button {
                turn(1)
            } label: {
                Label("Newer", systemImage: "chevron.right")
            }
            .keyboardShortcut("]", modifiers: .command)
            .disabled(history.neighbor(1) == nil)
            Text(position)
                .foregroundStyle(.secondary)
            Spacer()
            Toggle("Show Values", isOn: $history.showsValues)
                .toggleStyle(.button)
                .tint(history.showsValues ? Theme.fill : Theme.brand)
        }
    }

    /// Which change is open, of the ones the pages go through.
    private var position: LocalizedStringResource {
        guard let open = history.stops.firstIndex(of: history.page) else {
            return "Not changed since it was first backed up"
        }
        return history.lineSearch.isActive
            ? "Change \(open + 1) of \(history.stops.count) in these lines"
            : "Change \(open + 1) of \(history.stops.count)"
    }
}
