// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/Shell.swift (envsurance)
import Foundation

/// Runs a tool of macOS, such as tar or gzip, for a test to check a file the way a user would.
enum Shell {
    struct Result: Sendable {
        let status: Int32
        let output: Data
        let errors: String

        var text: String {
            String(decoding: output, as: UTF8.self)
        }
    }

    /// Runs `tool` and returns how it ended and what it wrote. Both of its pipes are read while it runs, so it never
    /// waits for room in one. Its end comes from the termination handler, as in `AgeTool`: `waitUntilExit()` turns the
    /// run loop of the thread it is called on, and on a thread the tests share it can wait there for good.
    static func run(_ tool: String, _ arguments: [String]) async throws -> Result {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        // A UTF-8 locale, as in Terminal, so tar reads and prints names beyond ASCII the same everywhere. And no
        // AppleDouble files: tar on macOS would otherwise add a `._` file for each file with extended attributes.
        process.environment = ["LC_ALL": "en_US.UTF-8", "PATH": "/usr/bin:/bin", "COPYFILE_DISABLE": "1"]
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        let (endings, ended) = AsyncStream.makeStream(of: Int32.self)
        process.terminationHandler = { finished in
            ended.yield(finished.terminationStatus)
            ended.finish()
        }
        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            throw error
        }
        let outputReader = outputPipe.fileHandleForReading
        let errorReader = errorPipe.fileHandleForReading
        async let produced = everything(from: outputReader)
        async let said = everything(from: errorReader)
        var status: Int32 = -1
        for await value in endings {
            status = value
        }
        let output = try await produced
        let errors = try await said
        return Result(status: status, output: output, errors: String(decoding: errors, as: UTF8.self))
    }

    /// What `handle` gives until the tool closes its end.
    private static func everything(from handle: FileHandle) async throws -> Data {
        try handle.readToEnd() ?? Data()
    }
}
