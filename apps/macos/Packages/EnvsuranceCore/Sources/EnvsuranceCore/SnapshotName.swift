// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/SnapshotName.swift (envsurance)
import Foundation

/// The name of a snapshot: `env-YYYY-MM-DD_HH-MM-SS.tar.gz.age`, the moment it was taken in the Mac's local
/// time, as shared/FORMAT.md describes it.
public enum SnapshotName {
    /// What every snapshot's name starts with.
    public static let prefix = "env-"
    /// What every snapshot's name ends with.
    public static let suffix = ".tar.gz.age"

    /// The name of a snapshot taken at `date`.
    public static func make(for date: Date, timeZone: TimeZone = .current) -> String {
        prefix + stamp(for: date, timeZone: timeZone) + suffix
    }

    /// `YYYY-MM-DD_HH-MM-SS` for `date` in `timeZone`.
    public static func stamp(for date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let day = [padded(parts.year, 4), padded(parts.month, 2), padded(parts.day, 2)].joined(separator: "-")
        let time = [padded(parts.hour, 2), padded(parts.minute, 2), padded(parts.second, 2)].joined(separator: "-")
        return day + "_" + time
    }

    /// When the snapshot named `fileName` was taken, read back from its name in `timeZone`, or nil when the
    /// name is not a snapshot's.
    public static func date(of fileName: String, timeZone: TimeZone = .current) -> Date? {
        guard
            fileName.hasPrefix(prefix),
            fileName.hasSuffix(suffix),
            fileName.count > prefix.count + suffix.count
        else {
            return nil
        }
        let stamp = fileName.dropFirst(prefix.count).dropLast(suffix.count)
        let halves = stamp.split(separator: "_", omittingEmptySubsequences: false)
        guard halves.count == 2 else {
            return nil
        }
        let day = halves[0].split(separator: "-", omittingEmptySubsequences: false)
        let time = halves[1].split(separator: "-", omittingEmptySubsequences: false)
        guard (day + time).map(\.count) == [4, 2, 2, 2, 2, 2] else {
            return nil
        }
        let numbers = (day + time).compactMap { Int($0) }
        guard
            numbers.count == 6,
            (1...12).contains(numbers[1]),
            (1...31).contains(numbers[2]),
            (0...23).contains(numbers[3]),
            (0...59).contains(numbers[4]),
            (0...59).contains(numbers[5])
        else {
            return nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = DateComponents(
            year: numbers[0], month: numbers[1], day: numbers[2],
            hour: numbers[3], minute: numbers[4], second: numbers[5]
        )
        return calendar.date(from: parts)
    }

    private static func padded(_ value: Int?, _ width: Int) -> String {
        let digits = String(value ?? 0)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}
