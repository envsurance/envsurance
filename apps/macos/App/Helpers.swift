// apps/macos/App/Helpers.swift (envsurance)
import Foundation

/// The command line tools the app carries: age and age-keygen, built from age's source by
/// scripts/build-age.sh and copied into the app by project.yml.
enum Helpers {
    static var folder: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Helpers", directoryHint: .isDirectory)
    }
}
