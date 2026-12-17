// Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/TemporaryFolder.swift (envsurance)
import Foundation

/// A folder of its own under the temporary directory, for a test that touches the disk.
struct TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "envsurance-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func remove() {
        // A folder left behind under the temporary directory changes no result, so a failure here is ignored.
        try? FileManager.default.removeItem(at: url)
    }
}
