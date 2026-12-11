import Foundation
import FoundationModelsCodeContext
import Synchronization

/// A `FileEventSource` test double whose subscription still delivers an event
/// after its end, as FSEvents can deliver a batch late, while a process
/// exits.
///
/// `start(rootDirectory:handler:)` keeps the handler. A `cancel()` or a
/// `stop()` of the subscription does not remove it, thus `deliverLateEvent(_:)` still reaches
/// the watcher after the stop.
final class LateDeliveringFileEventSource: FileEventSource {
    /// The handler of the last `start(rootDirectory:handler:)` call, or `nil`
    /// before the first call.
    private let handler = Mutex<(@Sendable (RawFileEvent) async -> Void)?>(nil)

    /// Creates a source with no handler yet.
    init() {}

    /// Keeps `handler` for `deliverLateEvent(_:)`.
    ///
    /// - Parameters:
    ///   - rootDirectory: Not used. The source watches nothing.
    ///   - handler: Gets each event that the test delivers.
    /// - Returns: A subscription whose `cancel()` and `stop()` do not remove
    ///   `handler`.
    func start(
        rootDirectory: URL,
        handler: @escaping @Sendable (RawFileEvent) async -> Void
    ) -> any FileEventSubscription {
        self.handler.withLock { $0 = handler }
        return LateDeliveringFileEventSubscription()
    }

    /// Delivers `event` to the handler of the last start, also after a stop
    /// of its subscription, and waits until the handler returns.
    ///
    /// - Parameter event: The event to deliver.
    func deliverLateEvent(_ event: RawFileEvent) async {
        let current = handler.withLock { $0 }
        await current?(event)
    }
}

/// The subscription of a `LateDeliveringFileEventSource`: `cancel()` and
/// `stop()` do nothing, thus the source continues to deliver, as a stream that delivers
/// one more batch after its stop.
private struct LateDeliveringFileEventSubscription: FileEventSubscription {
    func cancel() {}

    func stop() async {}
}
