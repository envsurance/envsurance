// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/AgeError.swift (envsurance)

/// Why a step that runs age or age-keygen failed.
public enum AgeError: Error, Sendable, Hashable {
    /// The helper is not in the app. Holds its file name.
    case missingTool(String)
    /// The helper is there and would not start. Holds its file name.
    case couldNotStart(String)
    /// The helper stopped with an error. Holds the first line it wrote about it.
    case failed(String)
    /// A signal ended the helper before it finished: it crashed, or macOS would not run it. Holds its file name
    /// and the signal.
    case stopped(String, signal: Int32)
    /// The helper finished but wrote something the app does not recognize.
    case unexpectedOutput
    /// A key or a file that is not post-quantum.
    case notPostQuantum
    /// The user pasted a classic key.
    case classicKey
    /// The user pasted something that is not a key.
    case invalidKey
    /// The key is a post-quantum key, but not the one this snapshot was encrypted to.
    case wrongKey
}
