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
/// end, and reads the signals. A stop that waits for the watch gives `.watchEndWaitBegan`
/// before its `.stopReturned`; a stop that does not wait gives no such signal. Thus the test
/// needs no sleep.
final class StopSignallingFileEventSource: FileEventSource {
    /// The source that watches.
    private let wrapped: any FileEventSource

    /// Gets each signal.
    private let signals: AsyncStream<StopSignal>.Continuation

    /// Holds the end of each watch while it is closed. `nil` for no hold.
    private let endGate: AsyncGate?

    /// Makes a source that forwards to `wrapped`.
    /// - Parameters:
    ///   - wrapped: The source that watches.
    ///   - signals: Gets `.watchEndWaitBegan` at each `stop()` of a subscription.
    ///   - endGate: Holds each `stop()` of a subscription, after its signal, until the test
    ///     opens the gate. Defaults to `nil` for no hold.
    init(wrapping wrapped: any FileEventSource, signals: AsyncStream<StopSignal>.Continuation, endGate: AsyncGate? = nil) {
        self.wrapped = wrapped
        self.signals = signals
        self.endGate = endGate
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
            signals: signals,
            endGate: endGate
        )
    }
}

/// The subscription of a `StopSignallingFileEventSource`.
private struct StopSignallingFileEventSubscription: FileEventSubscription {
    /// The subscription of the wrapped source.
    let wrapped: any FileEventSubscription

    /// Gets `.watchEndWaitBegan` at each `stop()`.
    let signals: AsyncStream<StopSignal>.Continuation

    /// Holds each `stop()` while it is closed. `nil` for no hold.
    let endGate: AsyncGate?

    func cancel() {
        wrapped.cancel()
    }

    func stop() async {
        signals.yield(.watchEndWaitBegan)
        await endGate?.waitUntilOpen()
        await wrapped.stop()
    }
}
