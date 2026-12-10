import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Tests for `Watcher.stopAndWaitForFlush()` while a flush runs: the stop returns only after the
/// flush ended, and the flush writes no path after the stop.
///
/// The flush step hook of the watcher holds the flush before the first path of its batch, at an
/// `AsyncGate`. The debounce timer runs on a `ManualClock`.
struct WatcherStopDuringFlushTests {
    /// The debounce interval of the watcher.
    private static let debounceInterval: Duration = .seconds(1)

    /// The real time that the stop task gets to begin its wait before the test opens the gate. A
    /// stop that waits for the flush gives the same result for each time; a stop that does not
    /// wait needs the time to return before the flush continues.
    private static let stopArrivalWindow: Duration = .milliseconds(100)

    /// The source files of the batch.
    private static let fileNames = ["a.rs", "b.rs"]

    /// A watcher whose flush is held before the first path of its batch.
    private struct HeldFlush {
        /// The watcher whose flush is held.
        let watcher: Watcher

        /// The index store of the watcher.
        let store: Store

        /// The gate that holds the flush before its first path.
        let gate: AsyncGate

        /// Records the release of the flush step and the return of the stop.
        let log: StopOrderLog
    }

    /// Starts a watcher on `root`, sends one event for each file of `fileNames`, and lets the
    /// debounce window pass, thus a flush starts and waits at the gate before its first path.
    /// - Parameter root: The workspace root, which holds the files of `fileNames`.
    /// - Returns: The watcher, its store, the gate of the flush, and the order log.
    private static func holdAFlush(in root: URL) async throws -> HeldFlush {
        let store = try Store(rootDirectory: root)
        let clock = ManualClock()
        let source = FakeFileEventSource()
        let gate = AsyncGate()
        let arrivals = Counter()
        let log = StopOrderLog()
        let watcher = Watcher(
            store: store,
            rootDirectory: root,
            eventSource: source,
            clock: clock,
            debounceInterval: debounceInterval,
            nudgeWorkers: {}
        )
        await watcher.setFlushStepHookForTesting {
            await arrivals.increment()
            await gate.waitUntilOpen()
            await log.record(.flushStepReleased)
        }
        await watcher.start()
        for fileName in fileNames {
            await source.emit(RawFileEvent(url: root.appendingPathComponent(fileName), kind: .changed))
        }
        await clock.waitForWaiter()
        clock.advance(by: debounceInterval)
        try await waitUntil { await arrivals.value > 0 }
        return HeldFlush(watcher: watcher, store: store, gate: gate, log: log)
    }

    /// Writes each file of `fileNames` into `root`.
    /// - Parameter root: The workspace root.
    private static func writeFiles(in root: URL) throws {
        for fileName in fileNames {
            try write("fn f() {}\n", to: fileName, in: root)
        }
    }

    /// Calls `stopAndWaitForFlush()` while the flush is held, then opens the gate, and waits for
    /// the stop.
    /// - Parameter held: The held flush.
    private static func stopWhileHeld(_ held: HeldFlush) async throws {
        let stop = Task {
            await held.watcher.stopAndWaitForFlush()
            await held.log.record(.stopReturned)
        }
        try await Task.sleep(for: stopArrivalWindow)
        await held.gate.open()
        await stop.value
    }

    /// A stop during a flush returns only after the held flush step continued and the flush ended.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aStopDuringAFlushReturnsOnlyAfterTheFlushEnded() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFiles(in: root)
            let held = try await Self.holdAFlush(in: root)

            try await Self.stopWhileHeld(held)

            #expect(await held.log.events == [.flushStepReleased, .stopReturned])
        }
    }

    /// A flush that a stop overtakes writes no further path: after the stop and the end of the
    /// flush, no file of the batch is dirty in the store.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aFlushThatAStopOvertakesWritesNoFurtherPath() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFiles(in: root)
            let held = try await Self.holdAFlush(in: root)

            try await Self.stopWhileHeld(held)
            await held.watcher.waitForQuiescence()

            #expect(try await held.store.drainTsDirty().isEmpty)
        }
    }
}
