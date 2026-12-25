// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/TestPaths.swift (envsurance)
import Foundation
import Testing

/// Folders of the repo the tests read, found from this file's own place in it.
enum TestPaths {
    /// apps/macos, five folders above this file.
    static let appFolder: URL = {
        var url = URL(filePath: #filePath)
        for _ in 0..<5 {
            url.deleteLastPathComponent()
        }
        return url
    }()

    /// The root of the repo, two folders above apps/macos.
    static let repoRoot: URL = appFolder.deletingLastPathComponent().deletingLastPathComponent()

    /// The shared test vectors, written by shared/file-rules/make-vectors.py.
    static let vectors = repoRoot.appending(path: "shared/file-rules/vectors.json", directoryHint: .notDirectory)

    /// The shared test vectors of stashed copies and histories, written by shared/history/make-vectors.py.
    static let historyVectors = repoRoot
        .appending(path: "shared/history/vectors.json", directoryHint: .notDirectory)

    /// The age helpers scripts/build-age.sh builds, which the gate runs before the tests: the copies signed for
    /// Terminal. The app's copies in `bin` inherit its sandbox, and macOS stops them anywhere else.
    static let ageFolder = appFolder.appending(path: ".build/tools/age/terminal", directoryHint: .isDirectory)

    /// Whether the age helpers are there. A test that needs them fails with this message when they are not.
    static var ageIsBuilt: Bool {
        FileManager.default.isExecutableFile(atPath: ageFolder.appending(path: "age").path(percentEncoded: false))
            && FileManager.default.isExecutableFile(
                atPath: ageFolder.appending(path: "age-keygen").path(percentEncoded: false)
            )
    }

    static let ageMissing: Comment = "The age helpers are not built. Run bash scripts/gate.sh, which builds them."
}
