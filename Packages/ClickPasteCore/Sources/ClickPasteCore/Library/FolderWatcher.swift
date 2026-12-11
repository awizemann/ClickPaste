import CoreServices
import Foundation
import Synchronization

/// Owns an FSEvents stream for one folder tree and signals each coalesced batch of changes.
///
/// `Sendable` because its only state is the stream reference guarded by a `Mutex`; the C callback
/// touches nothing but the event continuation, which is itself `Sendable`.
final class FolderWatcher: Sendable {
    /// The stream's address; the opaque pointer itself is not `Sendable`, its integer address is.
    private let stream = Mutex<UInt?>(nil)

    /// Starts watching `path` (recursively). FSEvents delivers events coalesced over `latency` seconds.
    /// Returns `nil` if the stream cannot be created or started.
    init?(path: String, latency: TimeInterval, onChange: AsyncStream<Void>.Continuation) {
        let box = Unmanaged.passRetained(ContinuationBox(onChange))
        var context = FSEventStreamContext(
            version: 0,
            info: box.toOpaque(),
            retain: nil,
            release: { info in
                if let info { Unmanaged<ContinuationBox>.fromOpaque(info).release() }
            },
            copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<ContinuationBox>.fromOpaque(info).takeUnretainedValue().continuation.yield()
        }
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot
        )
        guard let created = FSEventStreamCreate(
            nil, callback, &context, [path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags
        ) else {
            box.release()
            return nil
        }
        FSEventStreamSetDispatchQueue(created, DispatchQueue(label: "ClickPasteCore.FolderWatcher"))
        guard FSEventStreamStart(created) else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)  // also releases the box via the context's release callback
            return nil
        }
        let address = UInt(bitPattern: created)
        stream.withLock { $0 = address }
    }

    /// Stops the stream and releases it. Safe to call more than once.
    func stop() {
        let address = stream.withLock { value -> UInt? in
            defer { value = nil }
            return value
        }
        guard let address, let taken = OpaquePointer(bitPattern: address) else { return }
        FSEventStreamStop(taken)
        FSEventStreamInvalidate(taken)
        FSEventStreamRelease(taken)
    }

    deinit { stop() }
}

private final class ContinuationBox: Sendable {
    let continuation: AsyncStream<Void>.Continuation
    init(_ continuation: AsyncStream<Void>.Continuation) { self.continuation = continuation }
}
