// apps/macos/App/ScheduleChoices.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The three ways to time snapshots, each with its own choices.
struct ScheduleChoices: View {
    @Binding var schedule: Schedule

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("When", selection: $schedule.mode) {
                Text("When files change (recommended)")
                    .tag(Schedule.Mode.whenFilesChange)
                Text("On a schedule")
                    .tag(Schedule.Mode.interval)
                Text("At a set time")
                    .tag(Schedule.Mode.setTime)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            switch schedule.mode {
            case .whenFilesChange:
                Text("Saves a snapshot about a minute after you change a file. A daily check catches anything missed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .interval:
                Picker("Every", selection: $schedule.intervalMinutes) {
                    ForEach(Schedule.intervals, id: \.self) { minutes in
                        Text(ScheduleText.interval(minutes))
                            .tag(minutes)
                    }
                }
                .fixedSize()
            case .setTime:
                HStack {
                    Picker("Days", selection: $schedule.days) {
                        ForEach(Schedule.Days.allCases, id: \.self) { days in
                            Text(ScheduleText.days(days))
                                .tag(days)
                        }
                    }
                    .fixedSize()
                    DatePicker("at", selection: time, displayedComponents: .hourAndMinute)
                        .fixedSize()
                }
            }
        }
    }

    /// The set time as a date today, for the time picker.
    private var time: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: schedule.hour, minute: schedule.minute, second: 0, of: Date())
                    ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                schedule.hour = parts.hour ?? schedule.hour
                schedule.minute = parts.minute ?? schedule.minute
            }
        )
    }
}
