import Foundation
import FoundationModelsExtras
import FoundationModelsRanker
import Tracing

/// The public facade actor tying every subsystem in this package together for one workspace.
///
/// Ports plan.md's "Goal": one process, one workspace, one owner of the index and the LSP
/// servers. `init(rootDirectory:embedder:selection:)` opens (creating if necessary) the workspace's
/// `Store` and builds the shared `nonisolated let state: CodeContextState` observable exactly
/// once; `start()` reconciles the on-disk index against the workspace, detects projects, starts
/// the LSP supervisor, and then spawns the continuous background workers (indexing loop, per-server
/// LSP index workers, filesystem watcher) as owned structured-concurrency tasks; `stop()` tears
/// every one of those down, in order, before returning.
///
/// `start()` does not wait for the index. The indexing loop runs the first index pass, which can
/// be long for a large workspace, and `waitForFirstIndexPass()` waits for that pass.
///
/// Generic over `Connection` so tests can drive this facade entirely against
/// `FakeLanguageServerConnection` (see `Tests/FoundationModelsCodeContextTests/Support/`) without ever spawning
/// a real language-server process — production code uses the `where Connection ==
/// ProcessLanguageServerConnection` convenience initializer below, which is the only initializer
/// visible outside this module (the general initializer takes an internal `ConnectionFactory`, so
/// it can't itself be `public`).
///
/// Every op below is a thin pass-through to the already-built, independently tested op engines
/// (`SymbolOps`, `CallGraphOps`, `BlastRadiusOps`, `GrepCode`, `SearchCode`, `FindDuplicatesOps`,
/// `QueryAST`, `IndexAdmin`, `LiveOpsCore`, `LiveOpsExtended`, `DiagnosticsOps`) — this type's own
/// job is wiring lifetime and cross-cutting state (project detection, the LSP supervisor, the
/// `SearchCorpus` cache, and the observable `state`), not reimplementing any of them.
public actor CodeContext<Connection: LanguageServerConnection> {
    /// Unified, SwiftUI-observable snapshot of this workspace: detected projects, LSP daemon
    /// health, indexing progress, and live diagnostics. Created once in `init` and never replaced.
    public nonisolated let state: CodeContextState

    /// The workspace root this facade was opened for.
    ///
    /// Public so sibling packages can learn which root a resolved context is rooted at, and rebase
    /// context-relative paths (such as every `DiagnosticRecord.path`) onto a root of their own.
    /// `nonisolated` is safe because this is an immutable `let`: cross-actor reads are
    /// data-race-free, so consumers can read it without `await`.
    public nonisolated let rootDirectory: URL

    /// The embedder used by the tree-sitter worker's embedding step and by `searchCode(...)`, and
    /// the vector length that the embedder returns.
    ///
    /// The context keeps this one value for its life. Thus the index passes get the vector length
    /// from one probe vector only, at the first pass (see `MeasuredEmbedder`).
    ///
    /// `nil` means that the host turned the embedding layer off: no pass makes embeddings, and
    /// `searchCode(...)` and `findDuplicates(...)` throw `CodeContextError.embeddingDisabled`.
    private let measuredEmbedder: MeasuredEmbedder?

    /// Makes the selection configuration of each `searchCode(...)` call, from the ids of the
    /// candidates. The host gives it, and this package ships no model. There is no default, and
    /// there is no retrieval-only mode: each `searchCode(...)` call lets the selection model pick
    /// and order the retrieval hits. See `SelectionFactory`.
    private let selection: SelectionFactory

    /// The workspace's index store, opened once in `init`.
    private let store: Store

    /// The change log of the index: the feed of the `changes` subscription of the `codeContext`
    /// GraphQL endpoint. See `Store.indexChanges`.
    nonisolated var indexChanges: IndexChangeLog {
        store.indexChanges
    }

    /// The workspace's lazily-loaded, generation-invalidated search corpus, backing
    /// `searchCode(...)` and `findDuplicates(...)`.
    private let corpus: SearchCorpus

    /// Manages the fleet of LSP daemons for this workspace's detected projects.
    private let supervisor: LspSupervisor<Connection>

    /// Gives the server specs of the detected projects. `start()` uses it to find the LSP file
    /// extensions and the LSP index tasks, and the supervisor uses the same function, thus the
    /// two agree on the servers.
    private let serverSpecs: ServerSpecsForProjects

    /// The clock the index loop's idle sleep and the watcher's debounce timer wait against.
    /// Defaults to `ContinuousClock()`; tests inject a fake or a fast interval.
    private let clock: any Clock<Duration>

    /// The raw filesystem-change event source the watcher subscribes to. The host gives
    /// `FSEventsFileEventSource(watcher:)` with its one `FolderWatcher`; tests inject
    /// `FakeFileEventSource` so no real FSEvents stream (and its detached-queue teardown) is ever
    /// involved.
    ///
    /// `nil` means that the host turned the watcher off: `start()` makes no watcher, thus no
    /// filesystem event marks a file dirty. A later `rebuildIndex(layer:)` or a later `start()`
    /// finds the changes.
    private let eventSource: (any FileEventSource)?

    /// Records the duration and the file count of each index pass, and goes to the LSP
    /// supervisor and the LSP index workers.
    private let metrics: CodeContextMetrics

    /// The tracer of the spans of this context: the index pass, the watcher batch, the embed
    /// calls, the search, the symbol search and the grep. `nil` reads the bootstrapped tracer at
    /// the time of each span, see `CodeContextTracing.tracer(explicit:)`.
    private let tracer: (any Tracer)?

    /// How long the background index loop idles between passes when nothing new triggered it.
    private static var indexLoopIdleSleep: Duration {
        .milliseconds(CodeContextTiming.indexLoopIdleSleepMilliseconds)
    }

    /// How long a path must go quiet before the watcher flushes its batch: one second, the
    /// default of the public `Watcher` initializer.
    private static var watcherDebounceInterval: Duration { .seconds(1) }

    /// Default `maxResults` for the bounded index-scan queries (`getSymbol(...)`,
    /// `searchSymbol(...)`, `grepCode(...)`) that don't need a caller-tunable cap most of the time.
    ///
    /// It returns `CodeContextDefaults.maxQueryResults`, the one source of this value.
    ///
    /// A computed property, like `indexLoopIdleSleep` above: `CodeContext` is generic over
    /// `Connection`, and generic types can't have stored static properties. `@usableFromInline`,
    /// not `public`: `CodeContextManager`'s `public` fan-out methods refer to it from their default
    /// argument values, which requires at least this visibility, but it isn't meant as API surface
    /// in its own right.
    @usableFromInline
    static var defaultMaxQueryResults: Int { CodeContextDefaults.maxQueryResults }

    /// Default `includeSource` for the live ops (`definition(...)`, `typeDefinition(...)`,
    /// `implementations(...)`) that can optionally embed the resolved location's source text.
    ///
    /// It returns `CodeContextDefaults.includeSource`, the one source of this value. See
    /// `defaultMaxQueryResults`'s doc comment for why this is a computed, `@usableFromInline`
    /// property rather than a stored `private` constant.
    @usableFromInline
    static var defaultIncludeSource: Bool { CodeContextDefaults.includeSource }

    /// The phase of the lifecycle of a context.
    private enum LifecyclePhase {
        /// Before `start()`, after a `start()` that threw, and after `stop()` returned.
        case idle

        /// After `start()` began, and before `stop()` began.
        case started

        /// While `stop()` tears the context down. No index pass task starts in this phase, thus
        /// the stop cancels and awaits each pass task that exists.
        case stopping
    }

    /// The phase of the lifecycle of this context. It guards `start()` and `stop()` against
    /// being run twice or out of order, and `requestIndexPass()` against a pass during a stop.
    private var lifecyclePhase = LifecyclePhase.idle

    /// Whether `start()` has begun and `stop()` has not yet begun.
    private var isStarted: Bool {
        lifecyclePhase == .started
    }

    /// The last lifecycle call: `start()`, `stop()`, `stopLanguageServers()` or
    /// `startLanguageServers()`. Each lifecycle call waits until the call before it is complete
    /// (see `runAfterPriorLifecycleCalls(_:)`).
    private var lastLifecycleCall: Task<Void, Never>?

    /// The progress of the first index pass that the index loop runs after `start()`.
    private enum FirstIndexPass {
        /// No first pass runs: `start()` did not make one, or the pass is complete.
        case notRunning

        /// The first pass runs. The payload holds each `waitForFirstIndexPass()` call that
        /// waits for the pass, by wait identifier.
        case running(waiters: [Int: CheckedContinuation<Void, Never>])
    }

    /// The progress of the first index pass. `start()` sets `.running`, and the index loop sets
    /// `.notRunning` when the pass is complete, fails, or is cancelled.
    private var firstIndexPass = FirstIndexPass.notRunning

    /// The wait identifier of the subsequent `waitForFirstIndexPass()` call.
    private var nextFirstIndexPassWaiterID = 0

    /// The workspace's filesystem watcher, created and started in `start()`, `nil` before that and
    /// after `stop()`.
    private var watcher: Watcher?

    /// The one path filter instance of the workspace. The watcher loads its rules when it
    /// starts and loads them again when a rule file changes. Each other user of the filter must
    /// use this same instance, thus a rule change reaches each user.
    private let pathFilter: SharedPathFilter

    /// The background task that periodically requests an index pass (the pass task drains the
    /// tree-sitter/embedding layers) and publishes fresh `state.indexing`/`state.servers`
    /// snapshots. Cancelled and awaited in `stop()`.
    private var indexLoopTask: Task<Void, Never>?

    /// One caller that waits for an index pass.
    private struct IndexPassWaiter {
        /// The number of the pass request of the caller. The wait ends when a pass that started
        /// after this request is complete.
        let request: Int

        /// The continuation of the caller. It gets the result of the pass.
        let continuation: CheckedContinuation<Void, any Error>
    }

    /// The task that runs the index passes, one at a time. It is `nil` while no pass runs and no
    /// request waits. `stop()` cancels it and awaits it.
    private var indexPassTask: Task<Void, Never>?

    /// The number of pass requests up to now. Each `requestIndexPass()` call adds one.
    private var requestedIndexPassCount = 0

    /// The highest request number that a pass included. A pass includes each request that came
    /// before the pass started.
    private var servedIndexPassCount = 0

    /// The callers that wait for a pass, by wait identifier.
    private var indexPassWaiters: [Int: IndexPassWaiter] = [:]

    /// The wait identifier of the subsequent `requestIndexPassAndWait()` call.
    private var nextIndexPassWaiterID = 0

    /// Test-only: called at the start of each `requestIndexPassAndWait()` call, before the call
    /// requests its pass. A test holds a request of the index loop in it while `stop()` runs.
    private var indexPassRequestHookForTesting: (@Sendable () async -> Void)?

    /// One continuous drain task per LSP server spec with a non-empty extension set, each running
    /// `LSPIndexWorker.run(...)` until cancelled. Cancelled and awaited in `stop()`.
    private var lspIndexTasks: [Task<Void, Never>] = []

    /// File extensions (lowercased, no leading dot) covered by a currently detected server spec —
    /// i.e. a language for which some daemon is (or could be) managing LSP indexing. Recomputed in
    /// `start()` from the detected projects, and consulted by `markUncoveredLspFilesDone()` so a
    /// file whose language has no registered server is treated as trivially LSP-indexed (there is
    /// nothing for any worker to ever do for it) rather than staying dirty forever and blocking
    /// `state.isReady`.
    private var coveredLspExtensions: Set<String> = []

    /// Creates the facade for `rootDirectory`: opens (creating if necessary) the index store and
    /// builds the shared observable `state`. No indexing, project detection, or LSP activity
    /// happens until `start()` is called.
    ///
    /// Not `public`: `connectionFactory` is typed against the internal `ConnectionFactory`
    /// typealias, so this initializer can never satisfy a public declaration's visibility
    /// requirements. Production callers use the `where Connection ==
    /// ProcessLanguageServerConnection` convenience initializer below; tests call this one
    /// directly (via `@testable import`) with a factory that hands back
    /// `FakeLanguageServerConnection`s.
    ///
    /// - Parameters:
    ///   - rootDirectory: The workspace root to open. Enters exactly once, here.
    ///   - indexDirectory: The directory of the index (`kit.db`), or `nil` for
    ///     `<rootDirectory>/.code-context`. See `Store.init(rootDirectory:indexDirectory:)`.
    ///   - embedder: The embedder used for the tree-sitter worker's embedding step and for
    ///     `searchCode(...)`, or `nil` to turn the embedding layer off.
    ///   - selection: Makes the selection configuration of each `searchCode(...)` call. It is
    ///     required: the host picks the selection model. See `SelectionFactory`.
    ///   - clock: The clock the index loop and watcher debounce timer sleep against. Defaults to
    ///     `ContinuousClock()`; tests inject a faster or manually-driven clock.
    ///   - eventSource: The raw filesystem-change event source the watcher subscribes to, or `nil`
    ///     to turn the watcher off. It has no default: the host gives
    ///     `FSEventsFileEventSource(watcher:)` with its one `FolderWatcher`, and tests inject
    ///     `FakeFileEventSource`.
    ///   - autoInstall: The policy gating whether the supervisor may auto-install a `.notFound`
    ///     server's binary via its `ServerSpec.installer`, for each start of the language servers.
    ///     It has no default: the host states it from the person's setting.
    ///   - installRunner: The process-running seam the supervisor's `ServerInstaller` drives.
    ///     Defaults to `ProcessInstallRunner()`; tests inject a scripted `FakeInstallRunner` so an
    ///     auto-install integration test never spawns (or has any real side effect from) a real
    ///     installer command.
    ///   - metrics: Records the metrics of the index passes, the LSP index workers and the LSP
    ///     daemons. Defaults to `CodeContextMetrics()`, which records into the bootstrapped
    ///     `MetricsSystem` factory; tests give a `TestMetrics` factory.
    ///   - tracer: The tracer of the spans of this context. Defaults to `nil`, which reads the
    ///     bootstrapped tracer at the time of each span; tests give an `InMemoryTracer`. The LSP
    ///     request spans use the tracer of each connection, which `connectionFactory` makes.
    ///   - serverSpecs: Gives the server specs of the detected projects, to this context and to
    ///     its supervisor. Defaults to `ProjectDetection.serverSpecs(for:)`; tests give a function
    ///     that changes the specs, for example so that the binary lookup finds a fake binary.
    ///   - connectionFactory: Spawns a fresh connection for every LSP daemon the supervisor
    ///     creates. Production code passes `LSPDaemon.processConnectionFactory()`; tests pass one
    ///     backed by `FakeLanguageServerConnection`.
    /// - Throws: `CodeContextError.storage` if the index store can't be opened or migrated.
    init(
        rootDirectory: URL,
        indexDirectory: URL? = nil,
        embedder: PooledEmbedding?,
        selection: @escaping SelectionFactory,
        clock: any Clock<Duration> = ContinuousClock(),
        eventSource: (any FileEventSource)?,
        autoInstall: LspAutoInstall,
        installRunner: any InstallRunner = ProcessInstallRunner(),
        metrics: CodeContextMetrics = CodeContextMetrics(),
        tracer: (any Tracer)? = nil,
        serverSpecs: @escaping ServerSpecsForProjects = ProjectDetection.serverSpecs(for:),
        connectionFactory: @escaping ConnectionFactory<Connection>
    ) async throws {
        self.rootDirectory = rootDirectory
        measuredEmbedder = embedder.map { embedder in
            MeasuredEmbedder(embedder: BoundedEmbedder(embedder: embedder))
        }
        self.selection = selection
        self.clock = clock
        self.eventSource = eventSource
        self.metrics = metrics
        self.tracer = tracer
        self.serverSpecs = serverSpecs

        let store = try Store(rootDirectory: rootDirectory, indexDirectory: indexDirectory)
        self.store = store
        pathFilter = SharedPathFilter(rootDirectory: rootDirectory)
        corpus = SearchCorpus(store: store)
        state = await CodeContextState(rootDirectory: rootDirectory)
        supervisor = LspSupervisor(
            workspaceRoot: rootDirectory,
            clock: clock,
            autoInstall: autoInstall,
            installRunner: installRunner,
            metrics: metrics,
            serverSpecs: serverSpecs,
            connectionFactory: connectionFactory
        )
    }

    /// Cancels the index loop task, the index pass task and each LSP index task when a caller
    /// never calls `stop()`.
    ///
    /// None of those tasks holds the context while it waits: each one holds it only during one
    /// pass or one iteration (see `weakReference`). Thus a context that no caller holds deinits,
    /// at the latest after its current pass, and this `deinit` ends the tasks.
    ///
    /// An actor `deinit` cannot `await`, thus this does not stop the watcher, and it does not
    /// shut down an LSP daemon. A language server process stops only when the last reference to
    /// its `ProcessLanguageServerConnection` goes away: the `deinit` of the connection then kills
    /// the process group of the server. `stop()` is the full teardown. A host must call `stop()`
    /// (or `CodeContextManager.shutdown()`) before it exits.
    deinit {
        indexLoopTask?.cancel()
        indexPassTask?.cancel()
        for task in lspIndexTasks {
            task.cancel()
        }
    }

    // MARK: - Lifecycle

    /// Reconciles the on-disk index, detects projects, starts the LSP supervisor, and spawns the
    /// continuous background workers.
    ///
    /// This method does not run an index pass, thus its time does not depend on the parse and
    /// the embedding of the workspace. The index loop task runs the first pass immediately after
    /// this method makes the task. While that pass runs, each operation answers from the part of
    /// the index that is complete, and `waitForFirstIndexPass()` waits for the pass.
    ///
    /// Before this method returns, it publishes the index status that the reconcile gives. Thus
    /// `state.isReady` is `false` while files wait for a layer, not the vacuously-ready zero state
    /// `CodeContextState` starts in. `state.servers`/`state.indexing` continue to update from the
    /// background index loop as that catches up.
    ///
    /// Safe to call only once; a second call while already started is a no-op. A call that
    /// throws leaves this facade exactly as if `start()` had never been called — `isStarted`
    /// is reset to `false` and any LSP daemons the supervisor may have already spawned are shut
    /// down — so a caller is free to fix the underlying problem and retry `start()` rather than
    /// being stuck with a permanently-`true` `isStarted` guarding a facade that never actually
    /// started anything.
    ///
    /// A call during a `stop()`, a `stopLanguageServers()` or a `startLanguageServers()` waits
    /// until that call is complete (see `runAfterPriorLifecycleCalls(_:)`).
    /// - Throws: Rethrows `Reconciler.reconcile`'s and `ProjectDetection.detectProjects`'s
    ///   filesystem errors, and `LspSupervisor.start()`'s project-detection errors.
    public func start() async throws {
        try await runAfterPriorLifecycleCalls { try await self.performStart() }
    }

    /// Runs `operation` after each lifecycle call that came before it is complete, and gives its
    /// result.
    ///
    /// `start()`, `stop()`, `stopLanguageServers()` and `startLanguageServers()` each suspend at
    /// many points, and an actor lets a second call run at each of them. Without this order, a
    /// `start()` during a `stop()` makes new tasks and a new watcher that the rest of the stop
    /// drops without a cancel, and a `start()` that the stop does not see leaves language servers
    /// that run after the stop. Each call goes into one chain of tasks, thus the calls run one at
    /// a time in the order that they came.
    ///
    /// A cancel of the caller cancels its operation. The operation looks for cancellation where
    /// it can, and the next call in the chain starts when the operation ends.
    /// - Parameter operation: The body of the lifecycle call.
    /// - Returns: The value that `operation` gives.
    /// - Throws: The error that `operation` throws.
    private func runAfterPriorLifecycleCalls<Value: Sendable, Failure: Error>(
        _ operation: @escaping @Sendable () async throws(Failure) -> Value
    ) async throws(Failure) -> Value {
        let priorCall = lastLifecycleCall
        let call = Task<Result<Value, Failure>, Never> {
            await priorCall?.value
            do throws(Failure) {
                return .success(try await operation())
            } catch {
                return .failure(error)
            }
        }
        lastLifecycleCall = Task { _ = await call.value }
        let result = await withTaskCancellationHandler {
            await call.value
        } onCancel: {
            call.cancel()
        }
        return try result.get()
    }

    /// Does the work of one `start()`; see `start()` for the order of the lifecycle calls.
    /// - Throws: See `start()`.
    private func performStart() async throws {
        guard !isStarted else { return }
        lifecyclePhase = .started

        do {
            _ = try await Reconciler.reconcile(store: store, rootDirectory: rootDirectory)

            let projects = try ProjectDetection.detectProjects(rootDirectory: rootDirectory)
            await state.publishProjects(projects)

            try await supervisor.start()
            await publishServersStatus()

            let specs = serverSpecs(projects)
            coveredLspExtensions = Self.coveredExtensions(for: specs)

            // The reconcile found the files that wait for a layer. Publish that status now, so
            // that `state.isReady` is `false` until the first pass of the index loop is complete.
            await publishIndexingStatus()

            watcher = await startWatcher()

            firstIndexPass = .running(waiters: [:])
            let context = weakReference
            indexLoopTask = Task { [clock] in
                await Self.runIndexLoop(reference: context, clock: clock)
            }

            lspIndexTasks = specs.compactMap { spec in
                makeLspIndexTask(extensions: Self.extensions(forCommand: spec.command))
            }
        } catch {
            // Nothing above spawns a task or starts the watcher until every throwing step has
            // already succeeded, so on failure the only thing that might need tearing down is
            // the LSP supervisor itself — shutting it down is a harmless no-op if it never
            // started any daemon (or was never even reached). Resetting the phase to `.idle` here
            // (rather than leaving it `.started`) is what makes a caller's retry actually
            // re-attempt startup instead of silently no-op'ing against the `guard !isStarted`
            // above.
            await supervisor.shutdown()
            lifecyclePhase = .idle
            throw error
        }
    }

    /// A function that gives this context while a caller holds it, and `nil` after it deinits.
    ///
    /// A task that runs for the life of this context keeps this function, not the context. It
    /// holds the context only while one iteration runs, thus a context that a host drops with no
    /// `stop()` deinits, and its `deinit` cancels the task.
    private nonisolated var weakReference: @Sendable () -> CodeContext? {
        { [weak self] in self }
    }

    /// Makes the LSP index task of one server spec: it runs `LSPIndexWorker.run(...)` until it is
    /// cancelled.
    ///
    /// The task holds the parts of this context that the worker reads, and not the context
    /// itself: the worker reads the session of the server through a weak reference at each
    /// request. Thus the task does not keep a dropped context alive.
    /// - Parameter extensions: The file extensions of the server.
    /// - Returns: The task, or `nil` when the server has no file extension.
    private func makeLspIndexTask(extensions: [String]) -> Task<Void, Never>? {
        guard let firstExtension = extensions.first else { return nil }
        let context = weakReference
        return Task { [store, rootDirectory, pathFilter, clock, metrics] in
            try? await LSPIndexWorker<Connection>.run(
                store: store,
                rootDirectory: rootDirectory,
                pathFilter: pathFilter,
                extensions: extensions,
                sessionProvider: {
                    await context()?.supervisor.session(forFileExtension: firstExtension)
                },
                clock: clock,
                metrics: metrics
            )
        }
    }

    /// Makes the filesystem watcher of this context and starts it.
    ///
    /// `Watcher.start()` starts the event source off the Swift cooperative pool, thus a slow
    /// FSEvents start does not block a cooperative thread.
    ///
    /// `Watcher.start()` also loads the rules of the rule files into `pathFilter`. When the host
    /// gives no event source, no watcher does this, thus this method loads the rules one time.
    /// `SharedPathFilter.reload()` loads them off this actor.
    /// - Returns: The started watcher, or `nil` when the host turned the watcher off with a `nil`
    ///   event source.
    private func startWatcher() async -> Watcher? {
        guard let eventSource else {
            await pathFilter.reload()
            return nil
        }
        let watcher = Watcher(
            store: store,
            rootDirectory: rootDirectory,
            pathFilter: pathFilter,
            eventSource: eventSource,
            clock: clock,
            debounceInterval: Self.watcherDebounceInterval,
            tracer: tracer,
            nudgeWorkers: { [weak self] in
                await self?.nudgeIndexPass()
            }
        )
        await watcher.start()
        return watcher
    }

    /// `true` while this context has a filesystem watcher: after `start()` and before `stop()`,
    /// when the host gave an event source.
    var isWatching: Bool {
        watcher != nil
    }

    /// Test-only: installs `hook` as the flush step hook of the watcher of this context (see
    /// `Watcher.setFlushStepHookForTesting(_:)`). A no-op while the context has no watcher.
    /// - Parameter hook: Called before the change of each path of a flush, or `nil` for no hook.
    func setWatcherFlushStepHookForTesting(_ hook: (@Sendable () async -> Void)?) async {
        await watcher?.setFlushStepHookForTesting(hook)
    }

    /// Test-only: installs `hook` as `indexPassRequestHookForTesting`.
    /// - Parameter hook: Called before each `requestIndexPassAndWait()` requests its pass, or
    ///   `nil` for no hook.
    func setIndexPassRequestHookForTesting(_ hook: (@Sendable () async -> Void)?) {
        indexPassRequestHookForTesting = hook
    }

    /// Test-only: waits until no index pass task runs. A test calls it after `stop()` to see
    /// the store writes of each pass task that the stop left.
    func waitForIndexPassTaskForTesting() async {
        while let task = indexPassTask {
            await task.value
        }
    }

    /// Tears down everything `start()` spawned: cancels and awaits the index loop and every
    /// per-server LSP index task, stops the watcher, and shuts down every managed LSP daemon —
    /// each fully awaited before the next step starts, so no task, subprocess, or in-flight
    /// request from this workspace is still running once this method returns.
    ///
    /// A call during an index pass cancels that pass. The pass looks for cancellation
    /// before each file and before each embedding batch, and an embed call in flight ends at the
    /// cancel also when the embedder ignores the cancel (see `BoundedEmbedder`). Thus this method
    /// does not wait for the embedder. Each `waitForFirstIndexPass()` call that waits then
    /// returns, and each `rebuildIndex(layer:)` call that waits throws `CancellationError`.
    ///
    /// The method also ends the stream of each `changes(after:)` subscription of `indexChanges`,
    /// with no error. The change log stays open: a later subscription gets a new stream.
    ///
    /// Does not close `store` itself: this facade's indexed ops (`getSymbol(...)`,
    /// `searchSymbol(...)`, etc.) remain queryable against the on-disk index after `stop()`, so
    /// `store` stays a live, non-optional property for the actor's whole lifetime. Its underlying
    /// `DatabasePool` only closes once every reference to this `CodeContext` (including this
    /// actor's own) is released and it deinits — the same automatic-close-on-deallocation
    /// GRDB itself guarantees for any `DatabasePool`, not something `stop()` triggers early.
    ///
    /// Safe to call more than once; a call while not started is a no-op.
    ///
    /// A call during a `start()`, a `stopLanguageServers()` or a `startLanguageServers()` waits
    /// until that call is complete. A `start()` that comes during this call waits until this call
    /// is complete. Thus this call cancels and removes only the tasks that existed when it began
    /// (see `runAfterPriorLifecycleCalls(_:)`).
    ///
    /// The exit order of a host: `await context.stop()` for each context (or
    /// `await manager.shutdown()` of its `CodeContextManager`), THEN stop the host's
    /// `FolderWatcher`. After this method returns, no callback of this package starts work: a
    /// folder event that the event source still delivers starts no flush and no index pass (the
    /// stopped watcher ignores it), and a notification that a language server still sends starts
    /// no work (each released session takes no notification, see `LspSession.close()`). A watcher
    /// flush that began before the stop ends after the change of its current path (or after its
    /// compare of the whole workspace), and this method returns only after that flush ended (see
    /// `Watcher.stopAndWaitForFlush()`), thus no store write of the watcher runs after it returns.
    /// This method also returns only after the watch of the event source ended (see
    /// `FileEventSubscription.stop()`): with `FSEventsFileEventSource`, the host's `FolderWatcher`
    /// then has no route for the root of this context, also when this call overtook the start of
    /// that watch. A cancel of the caller ends the wait for the watch, and the watch then ends
    /// with no further call.
    /// No index pass starts while this method runs, also when the index loop or a
    /// `rebuildIndex(layer:)` call requests one (see `requestIndexPass()`), thus no store write of
    /// an index pass runs after it returns.
    public func stop() async {
        await runAfterPriorLifecycleCalls { await self.performStop() }
    }

    /// Does the work of one `stop()`; see `stop()` for the order of the lifecycle calls.
    private func performStop() async {
        guard isStarted else { return }
        lifecyclePhase = .stopping
        defer { lifecyclePhase = .idle }

        indexLoopTask?.cancel()
        await cancelIndexPasses()
        await indexLoopTask?.value
        indexLoopTask = nil
        finishFirstIndexPass()

        for task in lspIndexTasks {
            task.cancel()
        }
        for task in lspIndexTasks {
            await task.value
        }
        lspIndexTasks.removeAll()

        await watcher?.stopAndWaitForFlush()
        watcher = nil

        await supervisor.shutdown()

        await indexChanges.finishAll()
    }

    /// Waits until the first index pass after `start()` is complete.
    ///
    /// `start()` returns before the index is complete. A caller that needs the complete
    /// tree-sitter and embedding layers, for example a batch program or a test, calls this
    /// method after `start()`. A caller that can use a partial index does not call it.
    ///
    /// The method returns immediately when no first pass runs: before `start()`, after the pass
    /// is complete, and after `stop()`. It also returns when the pass fails, when `stop()`
    /// cancels the pass, and when the task of the caller is cancelled. Thus read `indexStatus()`
    /// to see how much of the index is complete. LSP indexing is not part of this pass, because
    /// it continues in its own tasks.
    public func waitForFirstIndexPass() async {
        guard case .running = firstIndexPass else { return }
        let waiterID = nextFirstIndexPassWaiterID
        nextFirstIndexPassWaiterID += 1
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                addFirstIndexPassWaiter(continuation, id: waiterID)
            }
        } onCancel: {
            // The cancellation handler is synchronous, thus it needs a task to get into the actor.
            Task { await self.cancelFirstIndexPassWaiter(id: waiterID) }
        }
    }

    /// Records one `waitForFirstIndexPass()` call that waits, or resumes it immediately when
    /// the first pass does not run or the task of the call is already cancelled.
    ///
    /// The call does not wait when its task is already cancelled, because the cancellation
    /// handler ran before this record and found no waiter.
    /// - Parameters:
    ///   - continuation: The continuation of the call that waits.
    ///   - id: The wait identifier of the call.
    private func addFirstIndexPassWaiter(_ continuation: CheckedContinuation<Void, Never>, id: Int) {
        guard !Task.isCancelled, case .running(var waiters) = firstIndexPass else {
            continuation.resume()
            return
        }
        waiters[id] = continuation
        firstIndexPass = .running(waiters: waiters)
    }

    /// Ends the wait of one `waitForFirstIndexPass()` call whose task is cancelled. A call for a
    /// caller that does not wait is a no-op.
    /// - Parameter id: The wait identifier of the call.
    private func cancelFirstIndexPassWaiter(id: Int) {
        guard case .running(var waiters) = firstIndexPass, let continuation = waiters.removeValue(forKey: id) else {
            return
        }
        firstIndexPass = .running(waiters: waiters)
        continuation.resume()
    }

    /// Marks the first index pass as not running and resumes each call that waits for it.
    /// A call while the first pass does not run is a no-op.
    private func finishFirstIndexPass() {
        guard case .running(let waiters) = firstIndexPass else { return }
        firstIndexPass = .notRunning
        for waiter in waiters.values {
            waiter.resume()
        }
    }

    // MARK: - Project detection

    /// Re-scans the workspace for projects and refreshes `state.projects`.
    ///
    /// Unlike `start()`'s one-time project detection, this does not restart the LSP supervisor or
    /// spawn new daemons for a newly detected server — it only updates `state.projects` so a
    /// caller (or a SwiftUI harness bound to `state`) sees the current project set. A later
    /// `start()`-style daemon spawn for a project detected only after `start()` already ran is out
    /// of this task's scope (this facade's project detection is a snapshot, refreshed on demand).
    ///
    /// The call never waits for index work. It is `nonisolated`, thus it does not wait for this
    /// actor, which the index loop uses. The `ProjectDetector` reads only the file tree, on a GCD
    /// queue of its own, thus the call does not use the index store, the embedder or the LSP
    /// supervisor, and it does not wait for a free thread of the cooperative pool. The update of
    /// `state.projects` goes onto the main actor, and the call does not wait for it to land.
    /// - Returns: The freshly detected projects (also published into `state.projects`).
    /// - Throws: Rethrows `ProjectDetector.detectProjects(rootDirectory:)`'s filesystem errors.
    @discardableResult
    public nonisolated func detectProjects() async throws -> [DetectedProject] {
        let projects = try await ProjectDetector.languageModules.detectProjectsOffCooperativePool(
            rootDirectory: rootDirectory
        )
        state.beginPublishingProjects(projects)
        return projects
    }

    // MARK: - Index status and rebuild

    /// A snapshot of per-layer indexing progress.
    ///
    /// The method reads the counts from the store and publishes them into `state.indexing`
    /// before it returns. Thus the snapshot shows the progress of a pass that runs, not only the
    /// result of the last complete pass. `IndexProgress.isEmbeddingEnabled` shows whether the
    /// host turned the embedding layer off.
    /// - Returns: The current `IndexProgress`.
    public func indexStatus() async -> IndexProgress {
        await publishIndexingStatus()
        return await state.indexing
    }

    /// A snapshot of every managed LSP daemon's current lifecycle state, read directly from
    /// `state.servers`.
    /// - Returns: The most recently published server statuses.
    public func lspStatus() async -> [ServerStatus] {
        await state.servers
    }

    /// Stops each language server of this workspace and keeps all other work of the context.
    ///
    /// A stopped server releases its file locks, thus a build cleanup (for example
    /// `swift package clean`) can run. The index loop, the watcher and the store continue to
    /// operate. The LSP index tasks also continue: each task sleeps while its server has no
    /// session, and it continues when `startLanguageServers()` starts the server again.
    ///
    /// The method publishes the new server states into `state.servers` before it returns.
    /// Before `start()` and after `stop()`, the method does nothing.
    ///
    /// A call during another lifecycle call waits until that call is complete. Thus a
    /// `startLanguageServers()` call immediately after this call starts the servers again after
    /// this call stopped them (see `runAfterPriorLifecycleCalls(_:)`).
    /// - Returns: The statuses that `lspStatus()` gives after the call.
    @discardableResult
    public func stopLanguageServers() async -> [ServerStatus] {
        await runAfterPriorLifecycleCalls { await self.performStopLanguageServers() }
    }

    /// Does the work of one `stopLanguageServers()`; see that method for the order of the
    /// lifecycle calls.
    /// - Returns: The statuses that `lspStatus()` gives after the call.
    private func performStopLanguageServers() async -> [ServerStatus] {
        guard isStarted else { return await lspStatus() }
        await supervisor.shutdown()
        await publishServersStatus()
        return await lspStatus()
    }

    /// Starts the language servers of this workspace again after `stopLanguageServers()`.
    ///
    /// The method runs a new project detection, thus a project marker that was added after
    /// `start()` also gets its server. A server whose binary is missing gets the auto install
    /// that `start()` gives. A server that runs is not started a second time.
    ///
    /// The method publishes the new server states into `state.servers` before it returns.
    /// Before `start()` and after `stop()`, the method does nothing.
    ///
    /// A call during another lifecycle call waits until that call is complete. Thus a call
    /// immediately after `stopLanguageServers()` starts the servers after the stop is complete,
    /// and gives one running server for each detected project (see
    /// `runAfterPriorLifecycleCalls(_:)`).
    /// - Returns: The statuses that `lspStatus()` gives after the call.
    /// - Throws: Rethrows the project detection errors of `LspSupervisor.start()`.
    @discardableResult
    public func startLanguageServers() async throws -> [ServerStatus] {
        try await runAfterPriorLifecycleCalls { try await self.performStartLanguageServers() }
    }

    /// Does the work of one `startLanguageServers()`; see that method for the order of the
    /// lifecycle calls.
    /// - Returns: The statuses that `lspStatus()` gives after the call.
    /// - Throws: See `startLanguageServers()`.
    private func performStartLanguageServers() async throws -> [ServerStatus] {
        guard isStarted else { return await lspStatus() }
        try await supervisor.start()
        await publishServersStatus()
        return await lspStatus()
    }

    /// Marks `layer` dirty across the whole workspace (via `IndexAdmin.rebuildIndex`), then
    /// immediately re-drains so `indexStatus()` reflects the rebuild rather than staying stale
    /// until the background index loop's next tick.
    ///
    /// Only one index pass runs at a time. When a pass runs during this call, the method does not
    /// start a second pass. It waits for a pass that started after the rebuild, because only
    /// such a pass is sure to drain each file that the rebuild marked.
    /// - Parameter layer: Which layer(s) to reset and re-drain.
    /// - Returns: Which layer was reset and how many files were marked dirty.
    /// - Throws: Rethrows `Store`'s storage errors, and `CancellationError` when `stop()` cancels
    ///   the pass, when the call comes during a `stop()` (no pass starts then), or when the task
    ///   of the caller is cancelled.
    @discardableResult
    public func rebuildIndex(layer: RebuildLayer) async throws -> RebuildIndexResult {
        let result = try await IndexAdmin.rebuildIndex(store: store, layer: layer)
        try await requestIndexPassAndWait()
        return result
    }

    // MARK: - Indexed ops

    /// See `SymbolOps.getSymbol(store:query:maxResults:)`.
    public func getSymbol(query: String, maxResults: Int = CodeContextDefaults.maxQueryResults) async throws -> GetSymbolResult {
        try await SymbolOps.getSymbol(store: store, query: query, maxResults: maxResults)
    }

    /// See `SymbolOps.searchSymbol(store:query:kind:maxResults:)`.
    ///
    /// The call runs in one `CodeContextTracing.SpanName.searchSymbol` span, which holds the limit
    /// and the result count. It never holds the query.
    public func searchSymbol(query: String, kind: SymbolMetaType? = nil, maxResults: Int = CodeContextDefaults.maxQueryResults) async throws -> [SearchSymbolMatch] {
        try await CodeContextSpans.withSearchSpan(
            CodeContextTracing.SpanName.searchSymbol,
            tracer: tracer,
            limit: maxResults,
            resultCount: \.count
        ) {
            try await SymbolOps.searchSymbol(store: store, query: query, kind: kind, maxResults: maxResults)
        }
    }

    /// See `SymbolOps.listSymbols(store:file:)`.
    public func listSymbols(file: String) async throws -> ListSymbolsResult {
        try await SymbolOps.listSymbols(store: store, file: file)
    }

    /// See `SymbolOps.allSymbols(store:)`.
    func allSymbols() async throws -> [SymbolLocation] {
        try await SymbolOps.allSymbols(store: store)
    }

    /// See `Store.isIndexed(filePath:)`.
    func isIndexed(file: String) async throws -> Bool {
        try await store.isIndexed(filePath: file)
    }

    /// See `CallGraphOps.callGraph(store:of:direction:maxDepth:)`.
    public func callGraph(
        of symbol: String,
        direction: CallGraphDirection = CodeContextDefaults.callGraphDirection,
        maxDepth: Int = CodeContextDefaults.callGraphMaxDepth
    ) async throws -> CallGraph {
        try await CallGraphOps.callGraph(store: store, of: symbol, direction: direction, maxDepth: maxDepth)
    }

    /// See `BlastRadiusOps.blastRadius(store:file:symbol:maxHops:)`.
    public func blastRadius(file: String, symbol: String? = nil, maxHops: Int = CodeContextDefaults.blastRadiusMaxHops) async throws -> BlastRadius {
        try await BlastRadiusOps.blastRadius(store: store, file: file, symbol: symbol, maxHops: maxHops)
    }

    /// Finds the impact of a set of changed files: the inbound callers of each
    /// symbol in the files of `scope`, in one walk.
    ///
    /// The scope is the same scope as the scope of
    /// `diagnostics(scope:severity:includeDependents:settleWindow:hardTimeout:perReportCap:)`:
    /// the working tree, a file or a glob, or the files that a commit changes.
    /// The resolution keeps each file whose extension the index reads, not
    /// only the files that a language server diagnoses, because the
    /// tree-sitter layer also makes call edges. See
    /// `BlastRadiusOps.blastRadius(store:files:maxHops:)` for the walk.
    ///
    /// - Parameters:
    ///   - scope: The files to start from.
    ///   - maxHops: The maximum number of hops to follow, clamped to `1...10`.
    /// - Returns: The roots of all the files of `scope`, plus per-hop impact summaries and totals. When no
    ///   file of `scope` has an indexed symbol, the result is empty.
    /// - Throws: Rethrows a `git` failure for `.workingTree` and `.sha`, and the storage errors of the index.
    public func blastRadius(
        scope: DiagnosticsScope,
        maxHops: Int = CodeContextDefaults.blastRadiusMaxHops
    ) async throws -> BlastRadius {
        let files = try await DiagnosticsScopeResolver.resolvePaths(
            scope: scope,
            rootDirectory: rootDirectory,
            keepsOnlyDiagnosable: false
        )
        return try await BlastRadiusOps.blastRadius(store: store, files: files, maxHops: maxHops)
    }

    /// Finds the impact of the files of several paths, in one walk: the
    /// `blastRadius(scope:maxHops:)` of the union of the files of each path.
    ///
    /// Each path is a file or a glob, as the scope `.file(_:)` reads it. A
    /// file of two paths counts one time. The `codeContext` endpoint gives it
    /// as `blastRadius(paths:)`.
    ///
    /// - Parameters:
    ///   - paths: The files or the globs, relative to the workspace root.
    ///   - maxHops: The maximum number of hops to follow, clamped to `1...10`.
    /// - Returns: The roots of all the files, plus per-hop impact summaries and totals. When no file has an indexed
    ///   symbol, the result is empty.
    /// - Throws: The storage errors of the index.
    func blastRadius(paths: [String], maxHops: Int) async throws -> BlastRadius {
        var files: [String] = []
        for path in paths {
            files += try await DiagnosticsScopeResolver.resolvePaths(
                scope: .file(path), rootDirectory: rootDirectory, keepsOnlyDiagnosable: false)
        }
        var seen: Set<String> = []
        return try await BlastRadiusOps.blastRadius(
            store: store, files: files.filter { file in seen.insert(file).inserted }, maxHops: maxHops)
    }

    /// See `GrepCode.run(store:pattern:languages:filePattern:maxResults:)`.
    ///
    /// The call runs in one `CodeContextTracing.SpanName.grepCode` span, which holds the limit and
    /// the match count. It never holds the pattern.
    public func grepCode(
        pattern: String,
        languages: [String] = CodeContextDefaults.grepLanguages,
        filePattern: String? = nil,
        maxResults: Int = CodeContextDefaults.maxQueryResults
    ) async throws -> GrepCodeResult {
        try await CodeContextSpans.withSearchSpan(
            CodeContextTracing.SpanName.grepCode,
            tracer: tracer,
            limit: maxResults,
            resultCount: \.matches.count
        ) {
            try await GrepCode.run(
                store: store, pattern: pattern, languages: languages, filePattern: filePattern, maxResults: maxResults
            )
        }
    }

    /// See `SearchCode.run(corpus:embedder:selection:query:topK:weights:tracer:)`. Retrieval ranks
    /// the chunks, and then the selection model of this context picks and orders the hits. The
    /// search opens its spans through the tracer of this context.
    /// - Throws: `CodeContextError.embeddingDisabled` when this context has no embedder, what the
    ///   selection factory throws, what the selection session throws, and the errors of
    ///   `SearchCode.run(corpus:embedder:selection:query:topK:weights:tracer:)`. A selection error
    ///   is the error of the call: the result is never the retrieval result in its place.
    public func searchCode(
        query: String,
        topK: Int = CodeContextDefaults.searchTopK,
        weights: SignalWeights = CodeContextDefaults.searchWeights
    ) async throws -> SearchCodeResult {
        let embedder = try requireEmbedder()
        return try await SearchCode.run(
            corpus: corpus, embedder: embedder, selection: selection, query: query, topK: topK, weights: weights, tracer: tracer
        )
    }

    /// The retrieval step of `searchCode(query:topK:weights:)`: the ranked candidates, with no
    /// selection model. `CodeContextManager` calls it for each root, and runs one selection over
    /// the merged candidates.
    ///
    /// See `SearchCode.retrieve(corpus:embedder:query:topK:weights:tracer:)`.
    /// - Throws: `CodeContextError.embeddingDisabled` when this context has no embedder, and the
    ///   errors of `SearchCode.retrieve(corpus:embedder:query:topK:weights:tracer:)`.
    internal func retrieveCode(query: String, topK: Int, weights: SignalWeights) async throws -> SearchCodeResult {
        let embedder = try requireEmbedder()
        return try await SearchCode.retrieve(
            corpus: corpus, embedder: embedder, query: query, topK: topK, weights: weights, tracer: tracer
        )
    }

    /// See `FindDuplicatesOps.findDuplicates(corpus:file:minSimilarity:minChunkBytes:maxPerChunk:)`.
    /// - Throws: `CodeContextError.embeddingDisabled` when this context has no embedder, because
    ///   the comparison uses the chunk embeddings, and the errors of
    ///   `FindDuplicatesOps.findDuplicates(corpus:file:minSimilarity:minChunkBytes:maxPerChunk:)`.
    public func findDuplicates(
        file: String? = nil,
        minSimilarity: Double = CodeContextDefaults.duplicateMinSimilarity,
        minChunkBytes: Int = CodeContextDefaults.duplicateMinChunkBytes,
        maxPerChunk: Int = CodeContextDefaults.duplicateMaxPerChunk
    ) async throws -> FindDuplicatesResult {
        _ = try requireEmbedder()
        return try await FindDuplicatesOps.findDuplicates(
            corpus: corpus, file: file, minSimilarity: minSimilarity, minChunkBytes: minChunkBytes, maxPerChunk: maxPerChunk
        )
    }

    /// Gives the embedder, for an operation that cannot give a useful result without the
    /// embedding layer.
    /// - Returns: The embedder of this context.
    /// - Throws: `CodeContextError.embeddingDisabled` when the host turned the embedding layer
    ///   off.
    private func requireEmbedder() throws -> PooledEmbedding {
        guard let measuredEmbedder else {
            throw CodeContextError.embeddingDisabled
        }
        return measuredEmbedder.embedder
    }

    /// See `QueryAST.run(rootDirectory:language:query:options:)`.
    public func queryAST(language: String, query: String, options: QueryASTOptions = QueryASTOptions()) async throws -> QueryASTResult {
        try QueryAST.run(rootDirectory: rootDirectory, language: language, query: query, options: options)
    }

    // MARK: - Live ops

    /// Finds the position for a position operation when the caller does not
    /// know the exact column: from a symbol name on or near the line, a
    /// 1-based column, or the first name on the line.
    ///
    /// See `PositionInference.resolve(text:line:character:symbol:)`.
    /// - Parameters:
    ///   - filePath: The file, relative to the workspace root.
    ///   - line: The zero-based line.
    ///   - character: The zero-based UTF-16 column, or `nil` when unknown.
    ///   - symbol: The name of the symbol at the position, or `nil`.
    /// - Returns: The position, with a note when it is not the one given.
    public func resolvePosition(filePath: String, line: Int, character: Int?, symbol: String?) -> ResolvedPosition {
        PositionInference.resolve(
            text: LanguageServerDocument.readText(relativePath: filePath, rootDirectory: rootDirectory),
            line: line,
            character: character,
            symbol: symbol
        )
    }

    /// See `LiveOpsCore.definition(store:session:rootDirectory:filePath:line:character:includeSource:)`.
    public func definition(filePath: String, line: Int, character: Int, includeSource: Bool = CodeContextDefaults.includeSource) async throws -> DefinitionResult {
        let session = await session(forFilePath: filePath)
        return try await LiveOpsCore<Connection>.definition(
            store: store, session: session, rootDirectory: rootDirectory, pathFilter: pathFilter,
            filePath: filePath, line: line, character: character, includeSource: includeSource
        )
    }

    /// See `LiveOpsCore.typeDefinition(store:session:rootDirectory:filePath:line:character:includeSource:)`.
    public func typeDefinition(filePath: String, line: Int, character: Int, includeSource: Bool = CodeContextDefaults.includeSource) async throws -> DefinitionResult {
        let session = await session(forFilePath: filePath)
        return try await LiveOpsCore<Connection>.typeDefinition(
            store: store, session: session, rootDirectory: rootDirectory, pathFilter: pathFilter,
            filePath: filePath, line: line, character: character, includeSource: includeSource
        )
    }

    /// See `LiveOpsCore.hover(store:session:rootDirectory:filePath:line:character:)`.
    public func hover(filePath: String, line: Int, character: Int) async throws -> HoverResult {
        let session = await session(forFilePath: filePath)
        return try await LiveOpsCore<Connection>.hover(
            store: store, session: session, rootDirectory: rootDirectory, pathFilter: pathFilter, filePath: filePath, line: line, character: character
        )
    }

    /// See `LiveOpsCore.references(store:session:rootDirectory:filePath:line:character:includeDeclaration:maxResults:)`.
    public func references(
        filePath: String,
        line: Int,
        character: Int,
        includeDeclaration: Bool = CodeContextDefaults.referencesIncludeDeclaration,
        maxResults: Int? = nil
    ) async throws -> ReferencesResult {
        let session = await session(forFilePath: filePath)
        return try await LiveOpsCore<Connection>.references(
            store: store, session: session, rootDirectory: rootDirectory, pathFilter: pathFilter, filePath: filePath, line: line, character: character,
            includeDeclaration: includeDeclaration, maxResults: maxResults
        )
    }

    /// See `LiveOpsCore.implementations(store:session:rootDirectory:filePath:line:character:includeSource:maxResults:)`.
    public func implementations(
        filePath: String,
        line: Int,
        character: Int,
        includeSource: Bool = CodeContextDefaults.includeSource,
        maxResults: Int = CodeContextDefaults.implementationsMaxResults
    ) async throws -> ImplementationsResult {
        let session = await session(forFilePath: filePath)
        return try await LiveOpsCore<Connection>.implementations(
            store: store, session: session, rootDirectory: rootDirectory, pathFilter: pathFilter, filePath: filePath, line: line, character: character,
            includeSource: includeSource, maxResults: maxResults
        )
    }

    /// See `LiveOpsExtended.codeActions(session:rootDirectory:filePath:startLine:startCharacter:endLine:endCharacter:diagnostics:only:)`.
    public func codeActions(
        filePath: String,
        startLine: Int,
        startCharacter: Int,
        endLine: Int,
        endCharacter: Int,
        diagnostics: [Diagnostic] = [],
        only: [String]? = nil
    ) async throws -> CodeActionsResult {
        let session = await session(forFilePath: filePath)
        return try await LiveOpsExtended<Connection>.codeActions(
            session: session, rootDirectory: rootDirectory, pathFilter: pathFilter, filePath: filePath,
            startLine: startLine, startCharacter: startCharacter, endLine: endLine, endCharacter: endCharacter,
            diagnostics: diagnostics, only: only
        )
    }

    /// See `LiveOpsExtended.renameEdits(session:rootDirectory:filePath:line:character:newName:)`.
    public func renameEdits(filePath: String, line: Int, character: Int, newName: String) async throws -> RenameEditsResult {
        let session = await session(forFilePath: filePath)
        return try await LiveOpsExtended<Connection>.renameEdits(
            session: session, rootDirectory: rootDirectory, pathFilter: pathFilter, filePath: filePath, line: line, character: character, newName: newName
        )
    }

    /// See `LiveOpsExtended.inboundCalls(store:session:rootDirectory:filePath:line:character:)`.
    public func inboundCalls(filePath: String, line: Int, character: Int) async throws -> InboundCallsResult {
        let session = await session(forFilePath: filePath)
        return try await LiveOpsExtended<Connection>.inboundCalls(
            store: store, session: session, rootDirectory: rootDirectory, pathFilter: pathFilter, filePath: filePath, line: line, character: character
        )
    }

    /// See `LiveOpsExtended.workspaceSymbols(supervisor:root:query:)`.
    public func workspaceSymbols(query: String) async throws -> WorkspaceSymbolsResult {
        try await LiveOpsExtended<Connection>.workspaceSymbols(supervisor: supervisor, root: pathFilter.root, query: query)
    }

    // MARK: - Diagnostics

    /// See `DiagnosticsOps.diagnostics(store:session:rootDirectory:scope:severity:includeDependents:settleWindow:hardTimeout:perReportCap:clock:)`.
    ///
    /// Routes through `supervisor.anySession()` for the live layer, matching
    /// `workspaceSymbols(query:)`'s document-less session routing: a diagnostics scope can span
    /// several files across several languages, so there is no single per-file session to resolve
    /// from up front.
    public func diagnostics(
        scope: DiagnosticsScope,
        severity: DiagnosticSeverity = CodeContextDefaults.diagnosticsSeverity,
        includeDependents: Bool = CodeContextDefaults.diagnosticsIncludeDependents,
        settleWindow: Duration = CodeContextDefaults.diagnosticsSettleWindow,
        hardTimeout: Duration = CodeContextDefaults.diagnosticsHardTimeout,
        perReportCap: Int = CodeContextDefaults.diagnosticsPerReportCap
    ) async throws -> DiagnosticsReport {
        let session = await supervisor.anySession()
        return try await DiagnosticsOps<Connection>.diagnostics(
            store: store, session: session, rootDirectory: rootDirectory, pathFilter: pathFilter, scope: scope,
            severity: severity, includeDependents: includeDependents,
            settleWindow: settleWindow, hardTimeout: hardTimeout, perReportCap: perReportCap, clock: clock
        )
    }

    // MARK: - Background index loop

    /// Runs the first index pass, then runs until cancelled: sleeps `indexLoopIdleSleep`, runs
    /// one more index pass when the store has work for a pass (else republishes
    /// `state.indexing`), and republishes `state.servers`.
    ///
    /// The first pass runs here and not in `start()`, because the parse and the embedding of a
    /// large workspace can be long, and `start()` must not wait for them.
    ///
    /// The loop does not run a pass when no file waits, because each pass writes one "enter" log
    /// record. An idle workspace thus writes no record. The watcher and `rebuildIndex(layer:)`
    /// request their passes directly, thus they do not wait for this loop.
    ///
    /// A sleep with no pass still republishes `state.indexing`. Each `LSPIndexWorker` indexes its
    /// files outside a pass, thus this refresh is the one that shows its progress, and that makes
    /// `state.isReady` `true` when the last LSP file is indexed.
    ///
    /// The loop holds the context only during the first pass and during one iteration, not during
    /// its sleep. Thus a context that a host drops with no `stop()` deinits, and the loop ends.
    /// - Parameters:
    ///   - reference: Gives the context, or `nil` after it deinits.
    ///   - clock: The clock of the idle sleep.
    private static func runIndexLoop(reference: @Sendable () -> CodeContext?, clock: any Clock<Duration>) async {
        await reference()?.runFirstIndexPass()
        while !Task.isCancelled {
            do {
                try await clock.sleep(for: indexLoopIdleSleep)
            } catch {
                return
            }
            guard !Task.isCancelled, let context = reference() else { return }
            await context.runIndexLoopIteration()
        }
    }

    /// Runs one iteration of the index loop after its sleep: a pass when the store has work for
    /// a pass, else a refresh of `state.indexing`, and then a refresh of `state.servers`.
    private func runIndexLoopIteration() async {
        if await hasIndexPassWork() {
            try? await requestIndexPassAndWait()
        } else {
            await publishIndexingStatus()
        }
        await publishServersStatus()
    }

    /// Tells if an index pass has work: a file waits for the tree-sitter layer, a file waits for
    /// the embedding layer while an embedder is set, or a file waits for the LSP layer and no LSP
    /// server covers its extension.
    ///
    /// A file that waits for the LSP layer and that an LSP server covers is the work of its
    /// `LSPIndexWorker`, not of a pass. When the store query fails, the method gives `true`, thus
    /// the pass runs and reports the failure.
    /// - Returns: `true` when a pass has work.
    private func hasIndexPassWork() async -> Bool {
        do {
            if try await store.hasDirtyFile(layer: .treeSitter) {
                return true
            }
            if measuredEmbedder != nil, try await store.hasDirtyFile(layer: .embedding) {
                return true
            }
            let covered = coveredLspExtensions
            return try await store.drainLspDirty().contains { relativePath in
                !covered.contains(Languages.normalizedFileExtension(ofPath: relativePath))
            }
        } catch {
            return true
        }
    }

    /// Runs the first index pass after `start()`, then resumes each `waitForFirstIndexPass()`
    /// call that waits.
    ///
    /// A pass that `stop()` cancels is not a failure, and it writes no log entry. Each other
    /// failure writes a log entry, and the subsequent passes of the loop try again.
    private func runFirstIndexPass() async {
        do {
            try await requestIndexPassAndWait()
        } catch is CancellationError {
            // `stop()` cancelled the pass. `stop()` reports nothing, thus no log entry.
        } catch {
            Log.index.error(
                "the first index pass failed",
                metadata: [CodeContextTracing.MetadataKey.errorType: Log.errorType(of: error)]
            )
        }
        await publishServersStatus()
        finishFirstIndexPass()
    }

    // MARK: - One index pass at a time

    /// Requests an index pass for the watcher, and does not wait for the pass.
    ///
    /// The watcher calls this method in its debounce task, and a new file event cancels that
    /// task. Thus the pass must not run in the task of the watcher. A call while this context is
    /// not started is a no-op, because `stop()` must not leave a pass that runs.
    private func nudgeIndexPass() {
        guard isStarted else { return }
        requestIndexPass()
    }

    /// Requests an index pass, and starts the pass task when no pass task runs.
    ///
    /// A request during a pass does not start a second pass. The pass task runs one more pass
    /// after the current pass is complete, and that one pass serves all the requests that came
    /// during the current pass.
    ///
    /// A request during a `stop()` starts no pass task: the stop cancels and awaits the pass
    /// task that exists, and a pass task that started after that would write the store after
    /// the stop returned. The index loop can make such a request while the stop waits for it,
    /// and `rebuildIndex(layer:)` can make one at each wait of the stop. Its caller then gets
    /// `CancellationError` (see `addIndexPassWaiter(_:id:)`).
    /// - Returns: The number of this request, for `addIndexPassWaiter(_:id:)`.
    @discardableResult
    private func requestIndexPass() -> Int {
        requestedIndexPassCount += 1
        if indexPassTask == nil, lifecyclePhase != .stopping {
            let context = weakReference
            indexPassTask = Task {
                await Self.runRequestedIndexPasses(reference: context)
            }
        }
        return requestedIndexPassCount
    }

    /// Requests an index pass, then waits until a pass that started after the request is
    /// complete. The index loop (the first pass included) and `rebuildIndex(layer:)` call this
    /// method.
    ///
    /// The pass runs in the pass task, not in the task of the caller. Thus the cancellation of
    /// the caller stops only this wait, and the pass continues for the other callers.
    /// - Throws: The error of the pass, and `CancellationError` when `stop()` cancels the pass or
    ///   when the task of the caller is cancelled.
    private func requestIndexPassAndWait() async throws {
        await indexPassRequestHookForTesting?()
        let request = requestIndexPass()
        let waiterID = nextIndexPassWaiterID
        nextIndexPassWaiterID += 1
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                addIndexPassWaiter(IndexPassWaiter(request: request, continuation: continuation), id: waiterID)
            }
        } onCancel: {
            // The cancellation handler is synchronous, thus it needs a task to get into the actor.
            Task { await self.cancelIndexPassWaiter(id: waiterID) }
        }
    }

    /// Records one caller that waits for a pass.
    ///
    /// The caller does not wait when its task is already cancelled, because the cancellation
    /// handler ran before this record and found no waiter. The caller also does not wait when no
    /// pass task runs, because no pass can then end the wait.
    /// - Parameters:
    ///   - waiter: The caller that waits.
    ///   - id: The wait identifier of the caller.
    private func addIndexPassWaiter(_ waiter: IndexPassWaiter, id: Int) {
        guard !Task.isCancelled, indexPassTask != nil else {
            waiter.continuation.resume(throwing: CancellationError())
            return
        }
        indexPassWaiters[id] = waiter
    }

    /// Ends the wait of one caller whose task is cancelled. A call for a caller that does not
    /// wait is a no-op.
    /// - Parameter id: The wait identifier of the caller.
    private func cancelIndexPassWaiter(id: Int) {
        indexPassWaiters.removeValue(forKey: id)?.continuation.resume(throwing: CancellationError())
    }

    /// Gives `result` to each caller whose request is not after `request`.
    /// - Parameters:
    ///   - request: The highest request number that the result is applicable to.
    ///   - result: The result of the pass.
    private func resumeIndexPassWaiters(upTo request: Int, with result: Result<Void, any Error>) {
        for (id, waiter) in indexPassWaiters where waiter.request <= request {
            indexPassWaiters[id] = nil
            waiter.continuation.resume(with: result)
        }
    }

    /// The body of the pass task: runs one pass at a time while a request is not served and the
    /// task is not cancelled.
    ///
    /// A failed pass also serves its requests, and its callers get the error. Thus a fault that
    /// stays does not make a loop without end, and the index loop tries again after its sleep.
    /// When `stop()` cancels the task, each caller that continues to wait gets
    /// `CancellationError`.
    ///
    /// The task holds the context only during one pass, thus a context that a host drops with no
    /// `stop()` deinits after its current pass.
    /// - Parameter reference: Gives the context, or `nil` after it deinits.
    private static func runRequestedIndexPasses(reference: @Sendable () -> CodeContext?) async {
        while let context = reference(), await context.runNextRequestedIndexPass() {}
    }

    /// Runs one pass for the requests that wait, or ends the pass task when no request waits or
    /// the task is cancelled.
    /// - Returns: `true` when a pass ran, thus the pass task looks for a request again; `false`
    ///   when the pass task ends.
    private func runNextRequestedIndexPass() async -> Bool {
        guard servedIndexPassCount < requestedIndexPassCount, !Task.isCancelled else {
            indexPassTask = nil
            resumeIndexPassWaiters(upTo: requestedIndexPassCount, with: .failure(CancellationError()))
            return false
        }
        let request = requestedIndexPassCount
        let result = await indexPassResult()
        servedIndexPassCount = request
        resumeIndexPassWaiters(upTo: request, with: result)
        return true
    }

    /// Cancels the pass task and waits until it is complete, for `stop()`.
    ///
    /// No request starts a new pass task while the stop runs (see `requestIndexPass()`), thus no
    /// pass runs when this method returns, and no pass starts before the stop returns.
    private func cancelIndexPasses() async {
        guard let task = indexPassTask else { return }
        task.cancel()
        await task.value
    }

    /// Runs one index pass and gives its result as a value.
    /// - Returns: `.success` for a complete pass, or `.failure` with the error of the pass.
    private func indexPassResult() async -> Result<Void, any Error> {
        do {
            try await runOneIndexPass()
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// Drains the tree-sitter/embedding layers for every currently dirty file, marks every file
    /// whose language has no registered LSP server as trivially LSP-indexed, and republishes
    /// `state.indexing`.
    ///
    /// Only the pass task calls this method, thus two passes cannot run at the same time. Each
    /// other place that needs a pass calls `requestIndexPass()` or `requestIndexPassAndWait()`.
    ///
    /// A complete pass records its duration in `metrics`, and adds the count of files that the
    /// tree-sitter worker drained under the `treesitter` layer. A pass that throws records
    /// nothing, because its duration does not measure a complete pass.
    ///
    /// The pass runs in one `CodeContextTracing.SpanName.indexPass` span, which holds the layer
    /// and the count of drained files. The pass can be long, thus it also writes one "enter" log
    /// record when it starts. The embed calls of the pass are child spans of this span.
    /// - Throws: Rethrows `Store`'s storage errors, and `CancellationError` when the task is
    ///   cancelled during the pass.
    private func runOneIndexPass() async throws {
        try await CodeContextSpans.withEnterRecord(
            CodeContextTracing.SpanName.indexPass,
            tracer: tracer,
            logger: Log.index,
            attributes: { $0[CodeContextTracing.AttributeKey.indexLayer] = CodeContextMetrics.dimensionValue(of: .treeSitter) },
            { span in
                let started = ContinuousClock.now
                let filesIndexed = try await TreeSitterWorker.run(
                    store: store,
                    rootDirectory: rootDirectory,
                    measuredEmbedder: measuredEmbedder,
                    embeddingBatchSize: TreeSitterWorker.defaultEmbeddingBatchSize,
                    tracer: tracer
                )
                span.attributes[CodeContextTracing.AttributeKey.indexFilesIndexed] = filesIndexed
                try await markUncoveredLspFilesDone()
                await publishIndexingStatus()
                metrics.recordIndexPass(duration: started.duration(to: .now))
                metrics.addFilesIndexed(filesIndexed, layer: .treeSitter)
            }
        )
    }

    /// Marks every dirty file whose extension isn't covered by any currently detected LSP server
    /// spec as LSP-indexed, without ever touching a file a spawned `LSPIndexWorker` is actually
    /// responsible for. See `coveredLspExtensions`'s doc comment for why this is necessary for
    /// `state.isReady` to ever become true in a workspace with no LSP-backed languages present.
    /// - Throws: Rethrows `Store`'s storage errors.
    private func markUncoveredLspFilesDone() async throws {
        let dirtyPaths = try await store.drainLspDirty()
        for relativePath in dirtyPaths where !coveredLspExtensions.contains(Languages.normalizedFileExtension(ofPath: relativePath)) {
            try await store.markIndexed(filePath: relativePath, layer: .lsp)
        }
    }

    /// Reads `IndexAdmin.indexStatus(store:)` and republishes it into `state.indexing` as an
    /// `IndexProgress`, swallowing any storage failure (logged, not propagated) since this is a
    /// best-effort background refresh, not a caller-facing operation.
    private func publishIndexingStatus() async {
        guard let status = try? await IndexAdmin.indexStatus(store: store) else { return }
        let progress = IndexProgress(
            filesWalked: status.totalFiles,
            filesParsed: status.treeSitterIndexedFiles,
            filesEmbedded: status.embeddedIndexedFiles,
            filesLspIndexed: status.lspIndexedFiles,
            filesLspUnavailable: await lspUnavailableFileCount(),
            isEmbeddingEnabled: measuredEmbedder != nil
        )
        await state.publishIndexing(progress)
    }

    /// Counts the LSP-dirty files whose language server is settled and does not run
    /// (`CodeContextState.isSettledAndNotRunning(_:)`), for `IndexProgress.filesLspUnavailable`.
    ///
    /// The files stay LSP-dirty. Thus when a `forceRestart()` starts the server later, the
    /// `LSPIndexWorker` of the server indexes them. A storage failure gives `0`, because this
    /// count is part of the best-effort refresh of `publishIndexingStatus()`.
    /// - Returns: The number of LSP-dirty files that no server can index now.
    private func lspUnavailableFileCount() async -> Int {
        let unavailableExtensions = Self.unavailableExtensions(for: await supervisor.status())
        guard !unavailableExtensions.isEmpty, let dirtyPaths = try? await store.drainLspDirty() else { return 0 }
        return dirtyPaths.count { unavailableExtensions.contains(Languages.normalizedFileExtension(ofPath: $0)) }
    }

    /// Reads `supervisor.status()` and republishes it into `state.servers`.
    private func publishServersStatus() async {
        await state.publishServers(await supervisor.status())
    }

    // MARK: - Session routing

    /// Resolves the live session for `filePath`'s extension, or `nil` if no managed daemon
    /// currently serves that language.
    /// - Parameter filePath: The file to route, relative to `rootDirectory`.
    /// - Returns: The routed session, or `nil` if unavailable.
    private func session(forFilePath filePath: String) async -> LspSession<Connection>? {
        await supervisor.session(forFileExtension: Languages.normalizedFileExtension(ofPath: filePath))
    }

    // MARK: - Server-spec extension mapping

    /// The file extensions (lowercased, no leading dot) covered by every `Languages.all` module
    /// whose `languageServer.command` is managed by one of `specs`.
    /// - Parameter specs: The detected, deduped server specs (see
    ///   `ProjectDetection.serverSpecs(for:)`).
    /// - Returns: The union of every covered module's `fileExtensions`.
    private static func coveredExtensions(for specs: [ServerSpec]) -> Set<String> {
        let commands = Set(specs.map(\.command))
        return Set(
            Languages.all
                .filter { module in module.languageServer.map { commands.contains($0.command) } ?? false }
                .flatMap { module in module.fileExtensions.map { $0.lowercased() } }
        )
    }

    /// The file extensions (lowercased, no leading dot) of every `Languages.all` module whose
    /// `languageServer.command` equals `command` — the extension set one spawned
    /// `LSPIndexWorker` task drains for the daemon managing `command`.
    /// - Parameter command: The server spec's command to match modules against.
    /// - Returns: The matching modules' extensions, in no particular order.
    private static func extensions(forCommand command: String) -> [String] {
        Languages.all
            .filter { module in module.languageServer?.command == command }
            .flatMap { module in module.fileExtensions.map { $0.lowercased() } }
    }

    /// The file extensions (lowercased, no leading dot) of every server in `servers` that is
    /// settled and does not run (`CodeContextState.isSettledAndNotRunning(_:)`).
    /// - Parameter servers: The status of each managed daemon.
    /// - Returns: The union of the extensions of each such server.
    private static func unavailableExtensions(for servers: [ServerStatus]) -> Set<String> {
        Set(
            servers
                .filter { CodeContextState.isSettledAndNotRunning($0.state) }
                .flatMap { extensions(forCommand: $0.command) }
        )
    }
}

/// The named time constants of `CodeContext`.
///
/// `CodeContext` is generic, and a generic type cannot hold a static stored property, thus the
/// constants are in this enum.
internal enum CodeContextTiming {
    /// The number of milliseconds in the idle sleep of the index loop between two passes.
    static let indexLoopIdleSleepMilliseconds = 300
}

extension CodeContext where Connection == ProcessLanguageServerConnection {
    /// Creates the facade for `rootDirectory`, wired to spawn real subprocess-backed LSP daemons.
    ///
    /// This is the only initializer visible outside this module — see plan.md's Goal:
    /// ```swift
    /// let context = try await CodeContext(
    ///     rootDirectory: ...,
    ///     embedder: someEmbedder,
    ///     selection: someFactory,
    ///     eventSource: FSEventsFileEventSource(watcher: hostFolderWatcher)
    /// )
    /// try await context.start()
    /// ```
    /// - Parameters:
    ///   - rootDirectory: The workspace root to open. Enters exactly once, here.
    ///   - embedder: The embedder used for the tree-sitter worker's embedding step and for
    ///     `searchCode(...)`. Give `nil` to turn the embedding layer off: the symbol, call graph
    ///     and language-server operations stay available, no pass makes embeddings, and
    ///     `searchCode(...)` and `findDuplicates(...)` throw `CodeContextError.embeddingDisabled`.
    ///   - selection: Makes the selection configuration of each `searchCode(...)` call, from the
    ///     ids of the candidates. It is required, with no default and no `nil`: the host picks the
    ///     selection model, and this package ships none. A selection error is the error of
    ///     `searchCode(...)`. See `SelectionFactory`.
    ///   - autoInstall: The policy gating whether the supervisor may auto-install a `.notFound`
    ///     server's binary via its `ServerSpec.installer`, for each start of the language servers.
    ///     It is required, with no default: the host states it from the person's setting.
    ///   - eventSource: The raw filesystem-change event source of the watcher. It is required,
    ///     with no default: this package makes no `FolderWatcher`. The host gives
    ///     `FSEventsFileEventSource(watcher:)` with the one `FolderWatcher` of its process, so the
    ///     process keeps one FSEvents stream. Give another `FileEventSource` to drive the watcher from
    ///     your own events. Give `nil` to turn the watcher off: then no FSEvents stream starts, and
    ///     a filesystem change gets into the index only at a later `rebuildIndex(layer:)` or a
    ///     later `start()`.
    ///   - indexDirectory: The directory of the index (`kit.db`). Defaults to `nil`, which gives
    ///     `<rootDirectory>/.code-context`. Give a directory outside the workspace to keep the
    ///     index out of it, for example when the workspace is in a synced folder.
    /// - Throws: `CodeContextError.storage` if the index store can't be opened or migrated.
    public init(
        rootDirectory: URL,
        embedder: PooledEmbedding?,
        selection: @escaping SelectionFactory,
        autoInstall: LspAutoInstall,
        eventSource: (any FileEventSource)?,
        indexDirectory: URL? = nil
    ) async throws {
        try await self.init(
            rootDirectory: rootDirectory,
            indexDirectory: indexDirectory,
            embedder: embedder,
            selection: selection,
            eventSource: eventSource,
            autoInstall: autoInstall,
            connectionFactory: LSPDaemon<ProcessLanguageServerConnection>.processConnectionFactory()
        )
    }
}
