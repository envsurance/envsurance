// apps/macos/App/History/HistoryPage.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// One page of a file's history: a version, when it was saved, and its lines, the ones that changed marked, or only the
/// lines that hold what the user looks for. Values stay hidden until the user shows them.
///
/// A page that is turning looks the same and answers nothing. It is drawn by SwiftUI alone, without the scroll view
/// and the text selection of a page that lies open: macOS draws those with views of its own, which need not follow
/// a page through the air.
struct HistoryPage: View {
    /// Which side of a change the page is on.
    enum Side {
        case before
        case after
    }

    let side: Side
    let version: FileVersion
    /// The places of the lines that changed.
    let changed: Set<Int>
    /// Which of the lines the page shows.
    let search: LineSearch
    let showsValues: Bool
    /// Takes this version into a restore. Nil on a page that is turning.
    let restore: (() -> Void)?

    /// More lines than the tallest page shows at once, for a page that is turning.
    private static let turningLines = 80
    private static let dateStyle = Date.FormatStyle.dateTime.year().month(.abbreviated).day().hour().minute()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(side == .before ? "Before" : "After")
                    .font(.headline)
                Text("Saved \(version.snapshot.date, format: Self.dateStyle)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let lines = version.lines {
                contents(of: lines, at: search.places(in: lines))
            } else {
                Text("""
                    This file isn't text, so there are no lines to show. It holds \
                    \(Int64(version.entry.contents.count), format: .byteCount(style: .file)).
                    """)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            if let restore {
                Button(action: restore) {
                    restoreLabel
                }
                .buttonStyle(.plain)
            } else {
                restoreLabel
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(HistoryPaper(side: side))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(side == .before ? "The version before the change" : "The version after the change"))
    }

    /// The lines at `places`, or that this version holds none of what the user looks for.
    @ViewBuilder
    private func contents(of lines: [String], at places: [Int]) -> some View {
        if places.isEmpty, search.isActive {
            Text("Not in this version.")
                .foregroundStyle(.secondary)
            Spacer()
        } else if restore == nil {
            VStack(alignment: .leading, spacing: 2) {
                rows(lines, at: Array(places.prefix(Self.turningLines)))
            }
            .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
            .clipped()
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    rows(lines, at: places)
                }
            }
            .textSelection(.enabled)
        }
    }

    private var restoreLabel: some View {
        Text("Restore This Version…")
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.15)))
            .contentShape(Rectangle())
    }

    private func rows(_ lines: [String], at places: [Int]) -> some View {
        ForEach(places, id: \.self) { place in
            row(lines[place], isChanged: changed.contains(place))
        }
    }

    /// One line, marked in color and, for a reader who can't tell the colors apart, with a sign: - for one that goes,
    /// + for one that comes.
    private func row(_ text: String, isChanged: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: isChanged ? (side == .before ? "-" : "+") : " ")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(verbatim: showsValues ? text : HiddenValues.hide(text))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout.monospaced())
        .padding(.horizontal, 4)
        .padding(.vertical, 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 4).fill(isChanged ? color.opacity(0.16) : Color.clear))
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(isChanged ? "Changed" : ""))
    }

    private var color: Color {
        side == .before ? .red : .green
    }
}
