// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/FolderWatcher.swift (envsurance)
import CoreServices
import Foundation

/// Tells when anything changes inside a set of folders, through macOS's file system events (FSEvents). It
/// says only that something changed and where; what changed is for a scan to find. Changes inside `.git` and
/// `node_modules` folders are passed over, since no file Envsurance saves lives there.
public actor FolderWatcher {
    /// The changes, one batch at a time. A batch is a second or two of changes.
    public nonisolated let changes: AsyncStream<[FolderChange]>
    private let relay: Relay
    // FSEvents delivers on a dispatch queue and nowhere else; the run loop way is deprecated. This queue is the
    // only one in the app: the callback below hands each batch to Swift concurrency at once.
    private let queue = DispatchQueue(label: "com.envsurance.folder-watcher")
    private var stream: FSEventStreamRef?

    /// A watcher that watches nothing until `watch` is called.
    public init() {
        let (changes, continuation) = AsyncStream.makeStream(
            of: [FolderChange].self,
            bufferingPolicy: .bufferingNewest(8)
        )
        self.changes = changes
        relay = Relay(continuation: continuation)
    }

    /// Watches `folders` in place of anything watched before. Returns false when macOS would not watch them.
    /// The app keeps each folder's security scope open while it is watched.
    @discardableResult
    public func watch(_ folders: [URL]) -> Bool {
        stop()
        guard !folders.isEmpty else {
            return true
        }
        let paths = folders.map { $0.path(percentEncoded: false) } as CFArray
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(relay).toOpaque(),
            retain: folderWatcherRetain,
            release: folderWatcherRelease,
            copyDescription: nil
        )
        guard let created = FSEventStreamCreate(
            nil,
            folderWatcherCallback,
            &context,
            paths,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            2.0,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents)
        ) else {
            return false
        }
        FSEventStreamSetDispatchQueue(created, queue)
        guard FSEventStreamStart(created) else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)
            return false
        }
        stream = created
        return true
    }

    /// Stops watching.
    public func stop() {
        guard let stream else {
            return
        }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    /// What the callback reaches the stream of changes through. The stream keeps it alive while it runs.
    final class Relay: Sendable {
        let continuation: AsyncStream<[FolderChange]>.Continuation

        init(continuation: AsyncStream<[FolderChange]>.Continuation) {
            self.continuation = continuation
        }

        /// Passes on the changes, without the ones inside `.git` or `node_modules`.
        func changed(_ changes: [FolderChange]) {
            let wanted = changes.filter { change in
                let path = change.path
                return !path.contains("/.git/") && !path.hasSuffix("/.git") && !path.contains("/node_modules/")
            }
            if !wanted.isEmpty {
                continuation.yield(wanted)
            }
        }
    }
}

/// What makes FSEvents report a place as a folder: a folder itself, or a change it could not name file by file,
/// which only a scan of that folder finds.
private let folderWatcherFolderFlags = FSEventStreamEventFlags(
    kFSEventStreamEventFlagItemIsDir | kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged
)

/// The function FSEvents calls with each batch, on the watcher's queue. Without the CF types flag, `paths` is
/// a C array of C strings.
private func folderWatcherCallback(
    _ stream: ConstFSEventStreamRef,
    _ info: UnsafeMutableRawPointer?,
    _ count: Int,
    _ paths: UnsafeMutableRawPointer,
    _ flags: UnsafePointer<FSEventStreamEventFlags>,
    _ ids: UnsafePointer<FSEventStreamEventId>
) {
    guard let info else {
        return
    }
    let relay = Unmanaged<FolderWatcher.Relay>.fromOpaque(info).takeUnretainedValue()
    let names = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
    var changed: [FolderChange] = []
    for index in 0..<count {
        let isFolder = flags[index] & folderWatcherFolderFlags != 0
        changed.append(FolderChange(path: String(cString: names[index]), isFolder: isFolder))
    }
    relay.changed(changed)
}

/// Keeps the relay alive while a stream holds it, so a late batch never reaches a relay that is gone.
private func folderWatcherRetain(_ info: UnsafeRawPointer?) -> UnsafeRawPointer? {
    guard let info else {
        return nil
    }
    _ = Unmanaged<FolderWatcher.Relay>.fromOpaque(info).retain()
    return info
}

/// Lets the relay go when the stream that held it is released.
private func folderWatcherRelease(_ info: UnsafeRawPointer?) {
    guard let info else {
        return
    }
    Unmanaged<FolderWatcher.Relay>.fromOpaque(info).release()
}
