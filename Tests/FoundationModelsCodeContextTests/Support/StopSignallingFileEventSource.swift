import Foundation
import FoundationModelsCodeContext

/// What a test of a stop sees first: the stop reached the wait for the end of the watch, or the
/// stop returned.
enum StopSignal: Sendable, Equatable {
    /// The `stop()` of a subscription was called.
    case watchEndWaitBegan

    /// The stop call of the test returned.
    case stopReturned
}

/// A `FileEventSource` that forwards to another source, and tells the test when the `stop()` of
/// a subscription is called.
///
/// A test holds the end of a watch, calls a stop in a task that yields `.stopReturned` at its
/// end, and reads the first signal. A stop that waits for the watch gives `.watchEndWaitBegan`;
/// a stop that does not wait gives `.stopReturned`. Thus the test needs no sleep.
final class StopSignallingFileEventSource: FileEventSource {
    /// The source that watches.
    private let wrapped: any FileEventSource

    /// Gets each signal.
    private let signals: AsyncStream<StopSignal>.Continuation

    /// Makes a source that forwards to `wrapped`.
    /// - Parameters:
    ///   - wrapped: The source that watches.
    ///   - signals: Gets `.watchEndWaitBegan` at each `stop()` of a subscription.
    init(wrapping wrapped: any FileEventSource, signals: AsyncStream<StopSignal>.Continuation) {
        self.wrapped = wrapped
        self.signals = signals
    }

    /// Starts the wrapped source.
    /// - Parameters:
    ///   - rootDirectory: The directory to watch.
    ///   - handler: Gets each event of the wrapped source.
    /// - Returns: A subscription that forwards to the subscription of the wrapped source.
    func start(
        rootDirectory: URL,
        handler: @escaping @Sendable (RawFileEvent) async -> Void
    ) -> any FileEventSubscription {
        StopSignallingFileEventSubscription(
            wrapped: wrapped.start(rootDirectory: rootDirectory, handler: handler),
            signals: signals
        )
    }
}

/// The subscription of a `StopSignallingFileEventSource`.
private struct StopSignallingFileEventSubscription: FileEventSubscription {
    /// The subscription of the wrapped source.
    let wrapped: any FileEventSubscription

    /// Gets `.watchEndWaitBegan` at each `stop()`.
    let signals: AsyncStream<StopSignal>.Continuation

    func cancel() {
        wrapped.cancel()
    }

    func stop() async {
        signals.yield(.watchEndWaitBegan)
        await wrapped.stop()
    }
}
