import FolderWatch
import FolderWatchTestSupport
import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Tests that a stop returns only after the folder watch ended: the shared `FolderWatcher` then
/// has no route for the folder.
///
/// Each watcher uses the fake service `GivenFolderEvents`. A `TestGate` holds the start of its
/// stream, thus `FolderWatcher.watch(_:)` does not return while the test holds the gate. No test
/// sleeps: each one reads the `StopSignal`s of its stop.
///
/// A stop of a `Watcher` gives two `.watchEndWaitBegan` signals: one of the removal that
/// `Watcher.stop()` starts, and one of the wait of `Watcher.stopAndWaitForFlush()`. A watcher
/// stop that does not wait gives `.stopReturned` in the place of the second one.
struct FileEventSubscriptionStopTests {
    /// A shared watcher and a source over it that tells the test about each stop.
    private struct SignallingWatch {
        /// The fake FSEvents service of the watcher.
        let service = GivenFolderEvents()

        /// The shared watcher.
        let watcher: FolderWatcher

        /// The source over `watcher`.
        let source: StopSignallingFileEventSource

        /// The signals of the stops, in order.
        let signals: AsyncStream<StopSignal>

        /// Gets the `.stopReturned` signal of the test.
        let continuation: AsyncStream<StopSignal>.Continuation

        init() {
            (signals, continuation) = AsyncStream<StopSignal>.makeStream()
            watcher = FolderWatcher(events: service, clock: GivenClock())
            source = StopSignallingFileEventSource(
                wrapping: FSEventsFileEventSource(watcher: watcher),
                signals: continuation
            )
        }

        /// Holds each later stream start of the watcher at `gate`.
        /// - Parameter gate: The gate that the test releases.
        func holdStreamStarts(at gate: TestGate) {
            service.onStart { [entry = gate.entry] _ in
                entry.recordArrival()
                entry.blockUntilReleased()
            }
        }

        /// Runs `stop` in a new task, which yields `.stopReturned` after it.
        /// - Parameter stop: The stop call under test.
        /// - Returns: The task. Its value is the states of the watcher when the stop returned.
        func runStop(_ stop: @escaping @Sendable () async -> Void) -> Task<[URL: FolderWatchState], Never> {
            Task { [watcher, continuation] in
                await stop()
                let states = watcher.states
                continuation.yield(.stopReturned)
                return states
            }
        }

        /// Waits for the next signal.
        /// - Returns: The signal, or `nil` when the task of the test is cancelled first.
        func nextSignal() async -> StopSignal? {
            var iterator = signals.makeAsyncIterator()
            return await iterator.next()
        }
    }

    /// The stop of a subscription whose watch runs returns after the watch ended. The handler
    /// holds the delivery of the first batch, thus the watch cannot end before the test opens
    /// its gate.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aStopOfARunningWatchReturnsWithNoRouteForTheFolder() async throws {
        try await withTemporaryWorkspace { root in
            let watch = SignallingWatch()
            let gate = AsyncGate()
            let (deliveries, delivered) = AsyncStream<Void>.makeStream()
            let subscription = watch.source.start(rootDirectory: root) { _ in
                delivered.yield()
                await gate.waitUntilOpen()
            }
            _ = await watch.service.nextMarker()
            watch.service.give(markerOf: root)
            var delivery = deliveries.makeAsyncIterator()
            await delivery.next()

            let stop = watch.runStop { await subscription.stop() }
            _ = await watch.nextSignal()
            await gate.open()

            #expect(await stop.value.isEmpty)
        }
    }

    /// A stop that overtakes a `watch(_:)` that still starts returns after that watch ended.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aStopThatOvertakesAStartingWatchReturnsWithNoRouteForTheFolder() async throws {
        try await withTemporaryWorkspace { root in
            let watch = SignallingWatch()
            let gate = TestGate()
            defer { gate.release() }
            watch.holdStreamStarts(at: gate)
            let subscription = watch.source.start(rootDirectory: root) { _ in }
            await gate.waitForArrival()

            let stop = watch.runStop { await subscription.stop() }
            _ = await watch.nextSignal()
            gate.release()

            #expect(await stop.value.isEmpty)
        }
    }

    /// A cancel of the caller ends its wait, also while the watch cannot end.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCancelledCallerOfTheStopReturnsWhileTheWatchStillStarts() async throws {
        try await withTemporaryWorkspace { root in
            let watch = SignallingWatch()
            let gate = TestGate()
            defer { gate.release() }
            watch.holdStreamStarts(at: gate)
            let subscription = watch.source.start(rootDirectory: root) { _ in }
            await gate.waitForArrival()
            let stop = watch.runStop { await subscription.stop() }
            _ = await watch.nextSignal()

            stop.cancel()

            // The read of the signal ends at the time limit of the test, thus a stop that hangs
            // fails the test, and the `defer` releases the watch.
            #expect(await watch.nextSignal() == .stopReturned)

            // The watch must end before the workspace is removed.
            gate.release()
            await subscription.stop()
        }
    }

    /// `CodeContext.stop()` returns after the watch of its root ended, also when it overtakes the
    /// start of that watch.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aContextStopReturnsWithNoRouteForTheFolder() async throws {
        try await withTemporaryWorkspace { root in
            let watch = SignallingWatch()
            let gate = TestGate()
            defer { gate.release() }
            watch.holdStreamStarts(at: gate)
            let context = try await CodeContext<FakeLanguageServerConnection>(
                rootDirectory: root,
                embedder: nil,
                selection: selectingEveryCandidateFactory(),
                clock: ManualClock(),
                eventSource: watch.source,
                autoInstall: LspAutoInstall(isEnabled: false),
                connectionFactory: fakeConnectionFactory(pid: FakeRustServer.pid, processState: ProcessState())
            )
            try await context.start()
            await gate.waitForArrival()

            let stop = watch.runStop { await context.stop() }
            _ = await watch.nextSignal()
            _ = await watch.nextSignal()
            gate.release()

            #expect(await stop.value.isEmpty)
        }
    }

    /// A watcher stop that overtakes the start of the event source waits for the subscription
    /// that the source gives later, also after an earlier `stop()` that did not wait. The test
    /// holds the end of the watch until it saw both waits, thus the watch cannot end before the
    /// stop under test begins.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aWatcherStopThatOvertakesTheSourceStartWaitsForItsSubscription() async throws {
        try await withTemporaryWorkspace { root in
            let (signals, continuation) = AsyncStream<StopSignal>.makeStream()
            let recording = RecordingFileEventSource(isGated: true)
            let endGate = AsyncGate()
            let watcher = Watcher(
                store: try Store(rootDirectory: root),
                rootDirectory: root,
                eventSource: StopSignallingFileEventSource(wrapping: recording, signals: continuation, endGate: endGate),
                nudgeWorkers: {}
            )
            var startCalls = recording.startCalls.makeAsyncIterator()
            let start = Task { await watcher.start() }
            await startCalls.next()
            await watcher.stop()

            let stop = Task {
                await watcher.stopAndWaitForFlush()
                continuation.yield(.stopReturned)
            }
            recording.openGate()
            var iterator = signals.makeAsyncIterator()
            let waits = [await iterator.next(), await iterator.next()]
            await endGate.open()
            await stop.value
            await start.value

            #expect(waits == [.watchEndWaitBegan, .watchEndWaitBegan])
        }
    }

    /// After `stopAndWaitForFlush()` the watcher holds no watch that ended.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aWatcherStopThatWaitsKeepsNoEndedWatch() async throws {
        try await withTemporaryWorkspace { root in
            let watcher = Watcher(
                store: try Store(rootDirectory: root),
                rootDirectory: root,
                eventSource: RecordingFileEventSource(),
                nudgeWorkers: {}
            )
            await watcher.start()

            await watcher.stopAndWaitForFlush()

            #expect(await watcher.cancelledWatchCount == 0)
        }
    }

    /// A host that only calls `stop()` does not collect the ended watches: the watcher removes
    /// each one at its end.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aWatcherStopRemovesTheWatchAtItsEnd() async throws {
        try await withTemporaryWorkspace { root in
            let watcher = Watcher(
                store: try Store(rootDirectory: root),
                rootDirectory: root,
                eventSource: RecordingFileEventSource(),
                nudgeWorkers: {}
            )
            await watcher.start()

            await watcher.stop()
            await watcher.waitForCancelledWatchRemovals()

            #expect(await watcher.cancelledWatchCount == 0)
        }
    }

    /// A cancel of the caller ends its wait before the watch ended, thus the watcher keeps that
    /// watch for a later stop.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCancelledCallerOfTheWatcherStopKeepsTheWatchThatStillRuns() async throws {
        try await withTemporaryWorkspace { root in
            let watch = SignallingWatch()
            let gate = TestGate()
            defer { gate.release() }
            watch.holdStreamStarts(at: gate)
            let watcher = Watcher(
                store: try Store(rootDirectory: root),
                rootDirectory: root,
                eventSource: watch.source,
                nudgeWorkers: {}
            )
            await watcher.start()
            await gate.waitForArrival()
            let stop = watch.runStop { await watcher.stopAndWaitForFlush() }
            _ = await watch.nextSignal()
            _ = await watch.nextSignal()

            stop.cancel()
            _ = await stop.value

            #expect(await watcher.cancelledWatchCount == 1)

            // The watch must end before the workspace is removed.
            gate.release()
            await watcher.stopAndWaitForFlush()
        }
    }

    /// A watcher that no caller holds ends its watch: its `deinit` cancels the subscription.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReleasedWatcherCancelsItsSubscription() async throws {
        try await withTemporaryWorkspace { root in
            let source = RecordingFileEventSource()
            var watcher: Watcher? = Watcher(
                store: try Store(rootDirectory: root),
                rootDirectory: root,
                eventSource: source,
                nudgeWorkers: {}
            )
            await watcher?.start()

            watcher = nil

            #expect(source.stoppedSubscriptionCount == 1)
        }
    }
}
