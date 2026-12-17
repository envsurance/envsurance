// apps/macos/App/SetupStep.swift (envsurance)
import Foundation

/// The seven steps of setup, in order.
enum SetupStep: Int, CaseIterable, Identifiable {
    case welcome = 1
    case folders
    case what
    case leaveOut
    case whereWhen
    case key
    case allSet

    var id: Int {
        rawValue
    }

    var title: LocalizedStringResource {
        switch self {
        case .welcome:
            return "Welcome"
        case .folders:
            return "Folders"
        case .what:
            return "What to back up"
        case .leaveOut:
            return "Leave out"
        case .whereWhen:
            return "Where and when"
        case .key:
            return "Your key"
        case .allSet:
            return "All set"
        }
    }

    var next: SetupStep? {
        SetupStep(rawValue: rawValue + 1)
    }

    var previous: SetupStep? {
        SetupStep(rawValue: rawValue - 1)
    }
}
