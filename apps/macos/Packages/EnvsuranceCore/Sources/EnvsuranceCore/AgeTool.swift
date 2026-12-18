// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/AgeTool.swift (envsurance)
import Foundation

/// Runs the age helpers the app bundles: `age-keygen` for a key, `age` to encrypt. Both are built from age's
/// source by scripts/build-age.sh and run inside the app's sandbox. Data goes in and out through pipes and
/// open files, never through a file the helper opens by name, so a helper reaches nothing on its own.
public struct AgeTool: Sendable {
    /// The folder that holds `age` and `age-keygen`: `Contents/Helpers` in the app, `.build/tools/age/terminal`
    /// for the tests, whose copies carry no entitlements.
    public let folder: URL

    /// The helpers in `folder`.
    public init(folder: URL) {
        self.folder = folder
    }

    var age: URL {
        folder.appending(path: "age", directoryHint: .notDirectory)
    }

    var keygen: URL {
        folder.appending(path: "age-keygen", directoryHint: .notDirectory)
    }

    /// A new post-quantum key pair.
    public func generateKey() async throws -> AgeKey {
        let output = try await AgeTool.run(keygen, arguments: [], input: nil, output: nil)
        let lines = String(decoding: output, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init)
        let marker = "# public key: "
        guard
            let identity = lines.first(where: { $0.hasPrefix(AgeFormat.identityPrefix) }),
            let publicLine = lines.first(where: { $0.hasPrefix(marker) })
        else {
            throw AgeError.unexpectedOutput
        }
        let recipient = String(publicLine.dropFirst(marker.count))
        guard AgeFormat.identity(from: identity) == identity, AgeFormat.isRecipient(recipient) else {
            throw AgeError.notPostQuantum
        }
        return AgeKey(identity: identity, recipient: recipient)
    }

    /// The public half of a key the user pasted. A classic key and anything that is not a key are refused.
    public func recipient(forPasted pasted: String) async throws -> String {
        guard let identity = AgeFormat.identity(from: pasted) else {
            throw AgeFormat.holdsClassicIdentity(pasted) ? AgeError.classicKey : AgeError.invalidKey
        }
        let output: Data
        do {
            let input = Data((identity + "\n").utf8)
            output = try await AgeTool.run(keygen, arguments: ["-y"], input: input, output: nil)
        } catch AgeError.failed(_) {
            throw AgeError.invalidKey
        }
        let recipient = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard AgeFormat.isRecipient(recipient) else {
            throw AgeError.notPostQuantum
        }
        return recipient
    }

    /// Encrypts `plaintext` to the post-quantum public key `recipient`, writing the age file into `output`.
    /// The plaintext goes through a pipe and never touches the disk.
    public func encrypt(_ plaintext: Data, to recipient: String, writingTo output: FileHandle) async throws {
        guard AgeFormat.isRecipient(recipient) else {
            throw AgeError.notPostQuantum
        }
        let arguments = ["--encrypt", "--recipient", recipient]
        _ = try await AgeTool.run(age, arguments: arguments, input: plaintext, output: output)
    }

    /// Opens the snapshot `file` with the key `identity` and returns the compressed archive it holds. The key
    /// reaches age through a pipe (`--identity -`) and never touches the disk. In the app, `file` is a copy in
    /// the app's container, the one place the helper may read by name.
    public func open(_ file: URL, identity: String) async throws -> Data {
        guard AgeFormat.identity(from: identity) == identity else {
            throw AgeFormat.holdsClassicIdentity(identity) ? AgeError.classicKey : AgeError.invalidKey
        }
        let arguments = ["--decrypt", "--identity", "-", file.path(percentEncoded: false)]
        let input = Data((identity + "\n").utf8)
        do {
            return try await AgeTool.run(age, arguments: arguments, input: input, output: nil)
        } catch AgeError.failed(let message) where message.contains("no identity matched") {
            throw AgeError.wrongKey
        }
    }

    /// Decrypts the age file `file` with the key in `identityFile` into `output`. The tests use it to open what
    /// `encrypt` wrote. It names files to the helper, so it runs outside the app's sandbox only.
    func decrypt(_ file: URL, identityFile: URL, into output: URL) async throws {
        let arguments = [
            "--decrypt",
            "--identity", identityFile.path(percentEncoded: false),
            "--output", output.path(percentEncoded: false),
            file.path(percentEncoded: false),
        ]
        _ = try await AgeTool.run(age, arguments: arguments, input: nil, output: nil)
    }

    /// Runs `tool` and returns what it wrote to its standard output, or nothing when that went into `output`.
    /// The standard output is read while the tool runs, so a tool with more to say than a pipe holds never
    /// waits on the app.
    static func run(_ tool: URL, arguments: [String], input: Data?, output: FileHandle?) async throws -> Data {
        guard FileManager.default.isExecutableFile(atPath: tool.path(percentEncoded: false)) else {
            throw AgeError.missingTool(tool.lastPathComponent)
        }
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        // Nothing of the app's environment reaches the helper.
        process.environment = [:]
        let inputPipe = Pipe()
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        if input == nil {
            process.standardInput = FileHandle.nullDevice
        } else {
            process.standardInput = inputPipe
        }
        if let output {
            process.standardOutput = output
        } else {
            process.standardOutput = outputPipe
        }
        process.standardError = errorPipe
        let (endings, ended) = AsyncStream.makeStream(of: Ending.self)
        process.terminationHandler = { finished in
            let signaled = finished.terminationReason == .uncaughtSignal
            ended.yield(Ending(status: finished.terminationStatus, signaled: signaled))
            ended.finish()
        }
        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            throw AgeError.couldNotStart(tool.lastPathComponent)
        }
        let reader = outputPipe.fileHandleForReading
        async let collected = output == nil ? AgeTool.collect(reader) : Data()
        if let input {
            let writer = inputPipe.fileHandleForWriting
            // A helper that stops early closes its end of the pipe. With this flag the write then fails with an
            // error, where it would otherwise raise SIGPIPE and end the app. If the flag cannot be set, the
            // helper's exit status below still says what went wrong.
            _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            // A write that fails here changes nothing: the helper's exit status and error output tell the story.
            try? writer.write(contentsOf: input)
            // Closing tells the helper the input has ended. A failure leaves nothing open that matters.
            try? writer.close()
        }
        var ending = Ending(status: -1, signaled: false)
        for await value in endings {
            ending = value
        }
        // The error output is a line or two. A failure to read it only loses the wording.
        let errors = try? errorPipe.fileHandleForReading.readToEnd()
        let standardOutput: Data
        do {
            standardOutput = try await collected
        } catch {
            throw AgeError.unexpectedOutput
        }
        // A helper ended by a signal never finished: name the signal, and never read it as a refusal.
        guard !ending.signaled else {
            throw AgeError.stopped(tool.lastPathComponent, signal: ending.status)
        }
        guard ending.status == 0 else {
            throw AgeError.failed(AgeTool.firstLine(of: errors))
        }
        return standardOutput
    }

    /// How a helper ended.
    private struct Ending: Sendable {
        let status: Int32
        let signaled: Bool
    }

    /// Everything `handle` gives until the helper closes its end.
    private static func collect(_ handle: FileHandle) async throws -> Data {
        var data = Data()
        for try await byte in handle.bytes {
            data.append(byte)
        }
        return data
    }

    private static func firstLine(of data: Data?) -> String {
        let text = String(decoding: data ?? Data(), as: UTF8.self)
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return line.isEmpty ? "no message" : String(line.prefix(300))
    }
}
