import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Tests for a `Watcher` whose event source delivers an event after `stop()`,
/// as FSEvents can deliver a batch late while a process exits.
///
/// Each test drives a `LateDeliveringFileEventSource`, whose subscription
/// still delivers after its `stop()`, and a `ManualClock`, thus no test waits
/// on wall-clock time or on the real FSEvents API.
struct WatcherLateEventTests {
    /// A stopped watcher ignores an event that the source delivers after the
    /// stop: the event adds no pending work, thus no debounce timer and no
    /// flush can start for it.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aStoppedWatcherAddsNoPendingWorkForALateEvent() async throws {
        try await withTemporaryWorkspace { root in
            try write("fn a() {}", to: "a.rs", in: root)
            let source = LateDeliveringFileEventSource()
            let watcher = Watcher(
                store: try Store(rootDirectory: root),
                rootDirectory: root,
                eventSource: source,
                clock: ManualClock(),
                nudgeWorkers: {}
            )
            await watcher.start()
            await watcher.stop()

            await source.deliverLateEvent(RawFileEvent(url: root.appendingPathComponent("a.rs"), kind: .changed))

            #expect(await watcher.pendingEventCount == 0)
        }
    }
}
