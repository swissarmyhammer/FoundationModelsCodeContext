import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests for a folder event that the event source delivers after `CodeContext.stop()` or
/// `CodeContextManager.shutdown()` returned, as FSEvents can deliver a batch late while a host
/// exits.
///
/// Each test changes a source file after the stop, delivers its event through a
/// `LateDeliveringFileEventSource`, and then advances the `ManualClock` past the debounce window
/// of the watcher (the late flush trigger). No index work may start: the index status, the embed
/// calls, the LSP calls and the sleeps on the clock stay as they were at the stop.
struct CodeContextLateEventTests {
    /// The dimension of the fake embedding vectors.
    private static let dimension = 8

    /// The name of the source file that changes after the stop.
    private static let sourceFileName = "main.rs"

    /// What the index work of one context did up to now.
    private struct IndexWork: Equatable {
        /// The index status of the context: a store write of the watcher changes it.
        let status: IndexProgress

        /// The number of chunk-batch embed calls: an index pass makes them.
        let embedCallCount: Int

        /// The number of calls on the fake LSP connection: an LSP index task makes them.
        let lspCallCount: Int

        /// The number of sleeps on the clock: a debounce timer and the index loop make them.
        let clockSleepCallCount: Int
    }

    /// The spies that the tests read for `IndexWork`.
    private struct Spies {
        /// Records each embed call.
        let embedCalls = EmbedCallLog()

        /// Gets the fake LSP connection of the context, when a server runs.
        let connection = Box<FakeLanguageServerConnection?>(nil)

        /// The clock of the context, its watcher and its LSP daemons.
        let clock = ManualClock()

        /// The event source that delivers after the stop.
        let eventSource = LateDeliveringFileEventSource()

        /// Reads what the index work of `context` did up to now.
        /// - Parameter context: The context to read the index status of.
        /// - Returns: The snapshot of the spies.
        func indexWork(of context: CodeContext<FakeLanguageServerConnection>) async -> IndexWork {
            IndexWork(
                status: await context.indexStatus(),
                embedCallCount: await embedCalls.batchSizes.count,
                lspCallCount: await connection.value?.calls.count ?? 0,
                clockSleepCallCount: clock.sleepCallCount
            )
        }

        /// Changes the source file, delivers its event late, and advances the clock past the
        /// debounce window of the watcher.
        /// - Parameter root: The workspace root.
        func changeTheSourceFileLate(in root: URL) async throws {
            try write("fn main() { changed(); }\n", to: CodeContextLateEventTests.sourceFileName, in: root)
            let url = root.appendingPathComponent(CodeContextLateEventTests.sourceFileName)
            await eventSource.deliverLateEvent(RawFileEvent(url: url, kind: .changed))
            clock.advance(by: watcherDebounceInterval)
        }
    }

    /// Writes the Rust workspace of the tests: one source file, the Cargo manifest, and the fake
    /// binary of the Rust server.
    /// - Parameters:
    ///   - root: The workspace root.
    ///   - binaryDirectory: The directory that gets the fake binary of the server.
    private static func writeWorkspace(root: URL, binaryDirectory: URL) throws {
        try write("fn main() {}\n", to: sourceFileName, in: root)
        try FakeRustServer.writeWorkspace(root: root, binaryDirectory: binaryDirectory)
    }

    /// After `stop()` returns, a late event and the late flush trigger start no index work: no
    /// store write, no index pass, no embed call, no LSP call and no timer.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aLateEventAfterStopStartsNoIndexWork() async throws {
        try await withTemporaryWorkspace { root in
            try await withTemporaryWorkspace { binaryDirectory in
                try Self.writeWorkspace(root: root, binaryDirectory: binaryDirectory)
                let spies = Spies()
                let context = try await CodeContext<FakeLanguageServerConnection>(
                    rootDirectory: root,
                    embedder: GatedEmbedder(vectorLength: Self.dimension, log: spies.embedCalls),
                    selection: selectingEveryCandidateFactory(),
                    clock: spies.clock,
                    eventSource: spies.eventSource,
                    autoInstall: LspAutoInstall(isEnabled: false),
                    serverSpecs: FakeRustServer.serverSpecs(searching: binaryDirectory),
                    connectionFactory: fakeConnectionFactory(
                        pid: FakeRustServer.pid,
                        processState: ProcessState(),
                        configureConnection: { connection in await spies.connection.set(connection) }
                    )
                )
                try await context.start()
                await context.waitForFirstIndexPass()
                await context.stop()
                let workAtTheStop = await spies.indexWork(of: context)

                try await spies.changeTheSourceFileLate(in: root)

                #expect(await spies.indexWork(of: context) == workAtTheStop)
            }
        }
    }

    /// The real time that the stop task gets to begin before the test releases the held flush. A
    /// stop that waits for the flush gives the same result for each time; a stop that does not
    /// wait needs the time to return before the flush continues.
    private static let stopArrivalWindow: Duration = .milliseconds(100)

    /// What a `stop()` during a held watcher flush showed.
    private struct StopDuringAFlush {
        /// The order of the release of the held flush step and the return of the stop.
        let events: [StopOrderLog.Event]

        /// The index status of the context when the stop returned.
        let statusAtTheStop: IndexProgress

        /// The index status of the context after the release of the flush and the end of the stop.
        let statusAfterTheRelease: IndexProgress
    }

    /// Starts a context on `root`, changes its source file, holds the flush of the watcher before
    /// its first path, and calls `stop()` while the flush is held. Then it releases the flush,
    /// waits for the stop, and gives the flush `stopArrivalWindow` to write after the stop.
    /// - Parameter root: The workspace root.
    /// - Returns: The order of the events and the index status at and after the stop.
    private static func stopDuringAHeldWatcherFlush(in root: URL) async throws -> StopDuringAFlush {
        try write("fn main() {}\n", to: sourceFileName, in: root)
        let clock = ManualClock()
        let source = FakeFileEventSource()
        let gate = AsyncGate()
        let arrivals = Counter()
        let log = StopOrderLog()
        let context = try await CodeContext<FakeLanguageServerConnection>(
            rootDirectory: root,
            embedder: nil,
            selection: selectingEveryCandidateFactory(),
            clock: clock,
            eventSource: source,
            autoInstall: LspAutoInstall(isEnabled: false),
            connectionFactory: fakeConnectionFactory(pid: FakeRustServer.pid, processState: ProcessState())
        )
        try await context.start()
        await context.waitForFirstIndexPass()
        await context.setWatcherFlushStepHookForTesting {
            await arrivals.increment()
            await gate.waitUntilOpen()
            await log.record(.flushStepReleased)
        }
        try write("fn main() { changed(); }\n", to: sourceFileName, in: root)
        await source.emit(RawFileEvent(url: root.appendingPathComponent(sourceFileName), kind: .changed))
        await clock.waitForWaiter(withDeadline: clock.now.advanced(by: watcherDebounceInterval))
        clock.advance(by: watcherDebounceInterval)
        try await waitUntil { await arrivals.value > 0 }

        let stop = Task {
            await context.stop()
            await log.record(.stopReturned)
            return await context.indexStatus()
        }
        try await Task.sleep(for: stopArrivalWindow)
        await gate.open()
        let statusAtTheStop = await stop.value
        try await Task.sleep(for: stopArrivalWindow)
        return StopDuringAFlush(
            events: await log.events,
            statusAtTheStop: statusAtTheStop,
            statusAfterTheRelease: await context.indexStatus()
        )
    }

    /// A `stop()` while a watcher flush runs returns only after that flush ended: the flush is
    /// held before its first path, the stop begins, and the stop returns after the test releases
    /// the flush.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aStopDuringAWatcherFlushReturnsOnlyAfterTheFlushEnded() async throws {
        try await withTemporaryWorkspace { root in
            let result = try await Self.stopDuringAHeldWatcherFlush(in: root)

            #expect(result.events == [.flushStepReleased, .stopReturned])
        }
    }

    /// A watcher flush that a `stop()` overtakes writes nothing to the store after the stop
    /// returned: the index status after the release of the flush is the status at the stop.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aWatcherFlushThatAStopOvertakesWritesNoStoreAfterTheStopReturned() async throws {
        try await withTemporaryWorkspace { root in
            let result = try await Self.stopDuringAHeldWatcherFlush(in: root)

            #expect(result.statusAfterTheRelease == result.statusAtTheStop)
        }
    }

    /// Suspends until the task of the caller is cancelled: it sleeps on a `ManualClock` that no
    /// test advances, and that sleep ends only at the cancel.
    private static func waitUntilCancelled() async {
        try? await ManualClock().sleep(for: watcherDebounceInterval)
    }

    /// An index pass that the index loop requests after `stop()` cancelled the loop writes nothing
    /// to the store after the stop returned.
    ///
    /// The hook holds the request of the first pass of the index loop until the stop cancels the
    /// loop, thus the loop requests its pass while the stop waits for the loop. The test then
    /// waits for each pass task that the stop left, and the index status must be the status
    /// before the stop: the dirty file of the reconcile stays dirty.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func anIndexPassThatTheLoopRequestsDuringAStopWritesNoStoreAfterTheStopReturned() async throws {
        try await withTemporaryWorkspace { root in
            try write("fn main() {}\n", to: Self.sourceFileName, in: root)
            let arrivals = Counter()
            let context = try await CodeContext<FakeLanguageServerConnection>(
                rootDirectory: root,
                embedder: nil,
                selection: selectingEveryCandidateFactory(),
                clock: ManualClock(),
                eventSource: nil,
                autoInstall: LspAutoInstall(isEnabled: false),
                connectionFactory: fakeConnectionFactory(pid: FakeRustServer.pid, processState: ProcessState())
            )
            await context.setIndexPassRequestHookForTesting {
                await arrivals.increment()
                await Self.waitUntilCancelled()
            }
            try await context.start()
            try await waitUntil { await arrivals.value > 0 }
            let statusBeforeTheStop = await context.indexStatus()

            await context.stop()
            await context.waitForIndexPassTaskForTesting()
            let statusAfterTheStop = await context.indexStatus()

            #expect(statusAfterTheStop == statusBeforeTheStop)
        }
    }

    /// After `shutdown()` of the manager returns, a late event and the late flush trigger start no
    /// index work in the context that the manager closed.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aLateEventAfterManagerShutdownStartsNoIndexWork() async throws {
        try await withTemporaryWorkspace { root in
            try write("fn main() {}\n", to: Self.sourceFileName, in: root)
            let spies = Spies()
            let manager = await CodeContextManager<FakeLanguageServerConnection>(
                embedder: GatedEmbedder(vectorLength: Self.dimension, log: spies.embedCalls),
                selection: selectingEveryCandidateFactory(),
                clock: spies.clock,
                eventSource: spies.eventSource,
                autoInstall: LspAutoInstall(isEnabled: false),
                connectionFactory: fakeConnectionFactory(pid: FakeRustServer.pid, processState: ProcessState())
            )
            let context = try await manager.context(for: root)
            await context.waitForFirstIndexPass()
            await manager.shutdown()
            let workAtTheShutdown = await spies.indexWork(of: context)

            try await spies.changeTheSourceFileLate(in: root)

            #expect(await spies.indexWork(of: context) == workAtTheShutdown)
        }
    }
}
