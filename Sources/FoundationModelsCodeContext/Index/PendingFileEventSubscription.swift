/// The subscription of a `FileEventSource` start that did not return yet.
///
/// `Watcher` holds one while it waits for `FileEventSource.start(rootDirectory:handler:)`. A stop
/// of the watcher in that time has no subscription to end, thus it ends this one: `cancel()`
/// makes `arrive(_:)` cancel the subscription of the source, and `stop()` waits for that
/// subscription and then for the end of its watch.
final class PendingFileEventSubscription: FileEventSubscription {
    /// What happened to the start.
    private struct Progress {
        /// The subscription that the source returned, or `nil` while its start runs.
        var subscription: (any FileEventSubscription)?

        /// `true` after a `cancel()`.
        var isCancelled = false
    }

    /// The progress, and the waits for the subscription of the source.
    private let progress = CancellableWaiters(Progress()) { progress in progress.subscription != nil }

    /// Keeps the subscription that the source returned, and cancels it when a `cancel()` came
    /// before it. Call it one time.
    /// - Parameter subscription: The subscription of the source.
    func arrive(_ subscription: any FileEventSubscription) {
        let isCancelled = progress.update { progress in
            progress.subscription = subscription
            return progress.isCancelled
        }
        if isCancelled {
            subscription.cancel()
        }
    }

    func cancel() {
        let subscription = progress.update { progress in
            progress.isCancelled = true
            return progress.subscription
        }
        subscription?.cancel()
    }

    func stop() async {
        cancel()
        await progress.wait()
        // `nil` when the task of the caller was cancelled before the source returned.
        await progress.read { progress in progress.subscription }?.stop()
    }
}
