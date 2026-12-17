// apps/macos/App/ScheduleText.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The words for a schedule, in the pickers and in the sentence that ends setup.
enum ScheduleText {
    static func interval(_ minutes: Int) -> LocalizedStringResource {
        switch minutes {
        case 15:
            return "Every 15 minutes"
        case 30:
            return "Every 30 minutes"
        case 60:
            return "Every hour"
        case 360:
            return "Every 6 hours"
        case 720:
            return "Every 12 hours"
        case 1440:
            return "Every 24 hours"
        default:
            return "Every \(minutes) minutes"
        }
    }

    static func days(_ days: Schedule.Days) -> LocalizedStringResource {
        switch days {
        case .everyDay:
            return "Every day"
        case .weekdays:
            return "Weekdays"
        case .mondays:
            return "Every Monday"
        case .fridays:
            return "Every Friday"
        case .sundays:
            return "Every Sunday"
        }
    }

    /// How a sentence says when backups run, such as "whenever your files change" or "every day at 6:00 PM".
    static func phrase(_ schedule: Schedule) -> Text {
        switch schedule.mode {
        case .whenFilesChange:
            return Text("whenever your files change")
        case .interval:
            switch schedule.intervalMinutes {
            case 15:
                return Text("every 15 minutes")
            case 30:
                return Text("every 30 minutes")
            case 60:
                return Text("every hour")
            case 360:
                return Text("every 6 hours")
            case 720:
                return Text("every 12 hours")
            default:
                return Text("every 24 hours")
            }
        case .setTime:
            let time = Calendar.current.date(
                bySettingHour: schedule.hour,
                minute: schedule.minute,
                second: 0,
                of: Date()
            ) ?? Date()
            let clock = Date.FormatStyle.dateTime.hour().minute()
            switch schedule.days {
            case .everyDay:
                return Text("every day at \(time, format: clock)")
            case .weekdays:
                return Text("on weekdays at \(time, format: clock)")
            case .mondays:
                return Text("every Monday at \(time, format: clock)")
            case .fridays:
                return Text("every Friday at \(time, format: clock)")
            case .sundays:
                return Text("every Sunday at \(time, format: clock)")
            }
        }
    }
}
