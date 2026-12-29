// apps/macos/App/MainPane.swift (envsurance)
import Foundation

/// The panes of Envsurance's window, in the order they stand: the backups, then what setup chose, step by step, the key
/// and the switches.
enum MainPane: String, CaseIterable {
    case backups
    case folders
    case what
    case leaveOut
    case whereWhen
    case key
    case general

    var title: LocalizedStringResource {
        switch self {
        case .backups:
            return "Backups"
        case .folders:
            return "Folders"
        case .what:
            return "What to Back Up"
        case .leaveOut:
            return "Leave Out"
        case .whereWhen:
            return "Where and When"
        case .key:
            return "Key"
        case .general:
            return "General"
        }
    }

    /// Its SF Symbol.
    var symbol: String {
        switch self {
        case .backups:
            return "clock.arrow.circlepath"
        case .folders:
            return "folder"
        case .what:
            return "checklist"
        case .leaveOut:
            return "minus.circle"
        case .whereWhen:
            return "externaldrive"
        case .key:
            return "key"
        case .general:
            return "gearshape"
        }
    }
}
