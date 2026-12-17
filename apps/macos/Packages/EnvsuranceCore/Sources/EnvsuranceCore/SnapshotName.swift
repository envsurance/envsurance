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

    private static func padded(_ value: Int?, _ width: Int) -> String {
        let digits = String(value ?? 0)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}
