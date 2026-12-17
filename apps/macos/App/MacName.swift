// apps/macos/App/MacName.swift (envsurance)
import Foundation
import SystemConfiguration

/// The name of this Mac, as System Settings shows it under General, then About.
enum MacName {
    static var current: String {
        if let name = SCDynamicStoreCopyComputerName(nil, nil) {
            return name as String
        }
        return String(localized: "This Mac")
    }
}
