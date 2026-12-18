// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/Shell.swift (envsurance)
import Foundation

/// Runs a tool of macOS, such as tar or gzip, for a test to check a file the way a user would.
enum Shell {
    struct Result {
        let status: Int32
        let output: Data
        let errors: String

        var text: String {
            String(decoding: output, as: UTF8.self)
        }
    }

    static func run(_ tool: String, _ arguments: [String]) throws -> Result {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        // A UTF-8 locale, as in Terminal, so tar reads and prints names beyond ASCII the same everywhere. And no
        // AppleDouble files: tar on macOS would otherwise add a `._` file for each file with extended attributes.
        process.environment = ["LC_ALL": "en_US.UTF-8", "PATH": "/usr/bin:/bin", "COPYFILE_DISABLE": "1"]
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        // Read before waiting, so a large output never fills the pipe and stalls the tool.
        let produced = try output.fileHandleForReading.readToEnd() ?? Data()
        let said = try errors.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        let message = String(decoding: said, as: UTF8.self)
        return Result(status: process.terminationStatus, output: produced, errors: message)
    }
}
