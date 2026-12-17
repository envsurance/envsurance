// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/TemporaryFolder.swift (envsurance)
import Foundation

/// A folder of its own under the temporary directory, for a test that touches the disk.
struct TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "envsurance-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// Writes each file, given by its path inside this folder, with the folders it needs.
    func write(_ files: [String: String]) throws {
        for (path, text) in files {
            try write(Data(text.utf8), to: path)
        }
    }

    /// Writes one file, given by its path inside this folder, with the folders it needs. Returns where it is.
    @discardableResult
    func write(_ data: Data, to path: String) throws -> URL {
        let file = url.appending(path: path, directoryHint: .notDirectory)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        return file
    }

    /// A folder inside this one, made with the folders above it. Returns where it is.
    @discardableResult
    func folder(_ path: String) throws -> URL {
        let folder = url.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func remove() {
        // A folder left behind under the temporary directory changes no result, so a failure here is ignored.
        try? FileManager.default.removeItem(at: url)
    }
}
