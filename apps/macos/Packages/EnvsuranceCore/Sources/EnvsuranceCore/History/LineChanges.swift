// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/History/LineChanges.swift (envsurance)

/// What changed between two versions of a file, line by line. Lines both hold in the same order are not changes.
/// shared/history holds the cases every version of Envsurance marks the same way.
public struct LineChanges: Sendable, Hashable {
    /// The places of the older version's lines that the newer one no longer holds.
    public let removed: Set<Int>
    /// The places of the newer version's lines that the older one didn't hold.
    public let added: Set<Int>

    /// The most pairs of lines compared one by one, a few megabytes of counts. A file with more has its lines
    /// matched by what they say alone.
    private static let mostPairs = 4_000_000

    /// The changes from `old` to `new`.
    public init(from old: [String], to new: [String]) {
        let shared = min(old.count, new.count)
        var start = 0
        while start < shared, old[start] == new[start] {
            start += 1
        }
        var end = 0
        while end < shared - start, old[old.count - 1 - end] == new[new.count - 1 - end] {
            end += 1
        }
        let first = Array(old[start..<(old.count - end)])
        let second = Array(new[start..<(new.count - end)])
        let found = first.count * second.count > LineChanges.mostPairs
            ? LineChanges.byContents(first, second)
            : LineChanges.inOrder(first, second)
        removed = Set(found.removed.map { $0 + start })
        added = Set(found.added.map { $0 + start })
    }

    private typealias Places = (removed: [Int], added: [Int])

    /// The lines outside the longest run both share in order: its lengths counted from the end, then followed from
    /// the start.
    private static func inOrder(_ first: [String], _ second: [String]) -> Places {
        let width = second.count + 1
        var longest = [Int32](repeating: 0, count: (first.count + 1) * width)
        for row in stride(from: first.count - 1, through: 0, by: -1) {
            for column in stride(from: second.count - 1, through: 0, by: -1) {
                longest[row * width + column] = first[row] == second[column]
                    ? longest[(row + 1) * width + column + 1] + 1
                    : max(longest[(row + 1) * width + column], longest[row * width + column + 1])
            }
        }
        var places: Places = ([], [])
        var row = 0
        var column = 0
        while row < first.count, column < second.count {
            if first[row] == second[column] {
                row += 1
                column += 1
            } else if longest[(row + 1) * width + column] >= longest[row * width + column + 1] {
                places.removed.append(row)
                row += 1
            } else {
                places.added.append(column)
                column += 1
            }
        }
        places.removed += row..<first.count
        places.added += column..<second.count
        return places
    }

    /// The lines of each version the other holds fewer of, whatever their order.
    private static func byContents(_ first: [String], _ second: [String]) -> Places {
        (unmatched(first, in: second), unmatched(second, in: first))
    }

    private static func unmatched(_ lines: [String], in others: [String]) -> [Int] {
        var left = Dictionary(others.map { ($0, 1) }, uniquingKeysWith: +)
        return lines.indices.filter { place in
            guard let count = left[lines[place]], count > 0 else {
                return true
            }
            left[lines[place]] = count - 1
            return false
        }
    }
}
