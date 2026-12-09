import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the lifecycle calls of `CodeContext` while an embed call does not answer and ignores
/// the cancel, and for a context that a host drops without `stop()`.
///
/// A call that does not end must fail its test and not stall the run. A `.timeLimit` alone does
/// not do that: the limit cancels the test, and a test body that waits for a call that ignores the
/// cancel still waits. Thus each test runs the call that can stall in a task of its own, marks a
/// `TaskEndFlag` at its end, and polls the flag with a time limit.
struct CodeContextStuckEmbedTests {
    /// The pid that each fake server process reports. No fixture has a project marker, thus no
    /// server starts.
    private static let fakeServerPid: Int32 = 1

    /// The longest real time that a test waits for a call to end, or for a dropped context to
    /// deinit.
    ///
    /// Source: with the fix in, the call returns, and the context deinits, in milliseconds. Thus
    /// this bound only sets how long a red run takes to fail; a green run never reaches it.
    private static let endTimeout: Duration = .seconds(10)

    /// The idle sleep of the index loop between two passes.
    private static let indexLoopIdleSleep: Duration = .milliseconds(CodeContextTiming.indexLoopIdleSleepMilliseconds)

    /// The number of idle ticks of the index loop in `noTickWait`.
    ///
    /// Source: the wait must be longer than one tick, so that a live loop, which wakes at the
    /// advance of the clock and sleeps again after one pass, would add one sleep call in it. Two
    /// ticks is the smallest whole number of ticks that is longer than one.
    private static let noTickWaitTickCount = 2

    /// The real time that a test waits to see that the index loop of a dropped context does not
    /// sleep again after the clock advances: `noTickWaitTickCount` idle ticks of the loop.
    private static let noTickWait: Duration = indexLoopIdleSleep * noTickWaitTickCount

    /// Makes a `CodeContext` for `rootDirectory` with a fake event source and a fake LSP
    /// connection factory.
    /// - Parameters:
    ///   - rootDirectory: The workspace root of the context.
    ///   - embedder: The embedder of the context, or `nil` to turn the embedding layer off.
    ///   - clock: The clock of the index loop and of the watcher.
    /// - Returns: The context, not started.
    private static func makeCodeContext(
        rootDirectory: URL,
        embedder: PooledEmbedding?,
        clock: any Clock<Duration> = ContinuousClock()
    ) async throws -> CodeContext<FakeLanguageServerConnection> {
        try await CodeContext<FakeLanguageServerConnection>(
            rootDirectory: rootDirectory,
            embedder: embedder,
            selection: selectingEveryCandidateFactory(),
            clock: clock,
            eventSource: FakeFileEventSource(),
            autoInstall: LspAutoInstall(isEnabled: false),
            connectionFactory: fakeConnectionFactory(pid: Self.fakeServerPid, processState: ProcessState())
        )
    }

    /// Writes one Swift file into `root`.
    /// - Parameter root: The workspace root.
    private static func writeFixture(in root: URL) throws {
        try write("func greet() -> String {\n    \"hello\"\n}\n", to: "Greeter.swift", in: root)
    }

    /// Runs `call` in a task of its own, and tells if the task ends before `endTimeout`.
    ///
    /// The task of `call` is not awaited. Thus a call that does not end does not stall the test.
    /// - Parameters:
    ///   - call: The call that can stall.
    ///   - beforeWait: Runs after the task of `call` starts and before the wait, with that task.
    /// - Returns: `true` when the call ended before `endTimeout`.
    /// - Throws: `CancellationError` when the task of the test is cancelled.
    private static func endsInTime(
        _ call: @escaping @Sendable () async -> Void,
        beforeWait: (Task<Void, Never>) -> Void = { _ in }
    ) async throws -> Bool {
        let endFlag = TaskEndFlag()
        let task = Task {
            defer { endFlag.markEnded() }
            await call()
        }
        beforeWait(task)
        return try await waitUntil(timeout: Self.endTimeout) { endFlag.hasEnded }
    }

    /// Starts a context on one fixture file with `embedder`, waits until one embed call waits in
    /// it, and gives the context to `body`. Then releases the embedder and stops the context, also
    /// when `body` throws.
    /// - Parameters:
    ///   - embedder: The embedder that does not answer.
    ///   - body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withStuckEmbedCall(
        _ embedder: StuckEmbedder,
        _ body: (CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let context = try await Self.makeCodeContext(rootDirectory: root, embedder: embedder)
            try await context.start()
            try await withAsyncCleanup {
                try await waitUntil { embedder.inFlightCallCount >= 1 }
                try await body(context)
            } cleanup: {
                await embedder.release()
                await context.stop()
            }
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func stopReturnsWhileAnEmbedCallIgnoresTheCancel() async throws {
        let embedder = StuckEmbedder()
        try await Self.withStuckEmbedCall(embedder) { context in
            let stopEnded = try await Self.endsInTime { await context.stop() }

            #expect(stopEnded, "stop() must not wait for an embed call that ignores the cancel")
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func releaseReturnsWhileAnEmbedCallIgnoresTheCancel() async throws {
        let embedder = StuckEmbedder()
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let manager = await CodeContextManager<FakeLanguageServerConnection>(
                embedder: embedder,
                selection: selectingEveryCandidateFactory(),
                eventSource: FakeFileEventSource(),
                autoInstall: LspAutoInstall(isEnabled: false),
                connectionFactory: fakeConnectionFactory(pid: Self.fakeServerPid, processState: ProcessState())
            )
            _ = try await manager.acquire(root: root)
            try await withAsyncCleanup {
                try await waitUntil { embedder.inFlightCallCount >= 1 }

                let releaseEnded = try await Self.endsInTime { await manager.release(root: root) }

                #expect(releaseEnded, "release(root:) must not wait for an embed call that ignores the cancel")
            } cleanup: {
                await embedder.release()
                await manager.shutdown()
            }
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCancelledWaitForFirstIndexPassReturnsWhileAnEmbedCallIgnoresTheCancel() async throws {
        let embedder = StuckEmbedder()
        try await Self.withStuckEmbedCall(embedder) { context in
            let waitEnded = try await Self.endsInTime {
                await context.waitForFirstIndexPass()
            } beforeWait: { task in
                task.cancel()
            }

            #expect(waitEnded, "a cancelled waitForFirstIndexPass() must return while the first pass does not end")
        }
    }

    /// Starts a context on one fixture file with no embedder and the index loop on `clock`, waits
    /// until the first pass is complete and the loop sleeps, and drops the context with no
    /// `stop()`.
    /// - Parameters:
    ///   - root: The workspace root.
    ///   - clock: The clock of the index loop.
    /// - Returns: A weak reference to the dropped context.
    private static func startAndDropContext(
        in root: URL,
        clock: ManualClock
    ) async throws -> WeakContext {
        try Self.writeFixture(in: root)
        let context = try await Self.makeCodeContext(rootDirectory: root, embedder: nil, clock: clock)
        try await context.start()
        await context.waitForFirstIndexPass()
        await clock.waitForWaiter()
        return WeakContext(context)
    }

    /// Waits until the context of `dropped` deinits, for `endTimeout` at most.
    /// - Parameter dropped: The weak reference to the dropped context.
    /// - Returns: `true` when the context deinited before `endTimeout`.
    /// - Throws: `CancellationError` when the task of the test is cancelled.
    private static func waitForDeinit(of dropped: WeakContext) async throws -> Bool {
        try await waitUntil(timeout: Self.endTimeout) { dropped.context == nil }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aContextDroppedWithoutStopDeinits() async throws {
        try await withTemporaryWorkspace { root in
            let dropped = try await Self.startAndDropContext(in: root, clock: ManualClock())

            let didDeinit = try await Self.waitForDeinit(of: dropped)

            #expect(didDeinit, "a context that no caller holds must deinit, also when nobody called stop()")
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theIndexLoopOfAContextDroppedWithoutStopStopsTicking() async throws {
        try await withTemporaryWorkspace { root in
            let clock = ManualClock()
            let dropped = try await Self.startAndDropContext(in: root, clock: clock)
            let didDeinit = try await Self.waitForDeinit(of: dropped)
            try #require(didDeinit, "a context that no caller holds must deinit")
            let sleepsAtDeinit = clock.sleepCallCount

            clock.advance(by: Self.indexLoopIdleSleep)
            let ticked = try await waitUntil(timeout: Self.noTickWait) { clock.sleepCallCount > sleepsAtDeinit }

            #expect(!ticked, "the index loop of a dropped context must not run another iteration")
        }
    }
}
